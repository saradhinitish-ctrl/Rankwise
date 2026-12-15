import 'dart:convert';
import 'dart:typed_data';
import 'bytes.dart';
import 'primitives.dart';

/// Pair root for an ordered pair (sender -> recipient). The static-static Diffie-Hellman is symmetric, so
/// direction is bound in through the HKDF info (sender and recipient ids), giving each direction its own chain.
Future<Uint8List> pairRoot({required List<int> staticShared, required String pid, required String sender, required String recipient}) =>
    Prim.hkdf(staticShared, info: lp([utf8.encode('rankwise-pair-v1'), utf8.encode(pid), utf8.encode(sender), utf8.encode(recipient)]));

/// Daily re-key: newRoot = HKDF(oldRoot || X25519(A_day, B_day)) (8.2).
Future<Uint8List> rekey({required List<int> oldRoot, required List<int> dayShared, required int day}) =>
    Prim.hkdf(concat([oldRoot, dayShared]), info: concat([utf8.encode('rankwise-day-rekey-v1'), be64(day)]));

Future<Uint8List> _chainStart(List<int> root) => Prim.hkdf(root, info: utf8.encode('rankwise-chain-v1'));

/// messageKey_n = HMAC(chain_n, 0x01); chain_{n+1} = HMAC(chain_n, 0x02). Used keys are discarded immediately.
class SendChain {
  SendChain._(this._chain, this.nextSeq);
  Uint8List _chain;
  int nextSeq;

  static Future<SendChain> start(List<int> root, {int firstSeq = 1}) async => SendChain._(await _chainStart(root), firstSeq);

  Future<({int seq, Uint8List key})> next() async {
    final key = await Prim.hmac(_chain, [0x01]);
    final nextChain = await Prim.hmac(_chain, [0x02]);
    zero(_chain);
    _chain = nextChain;
    return (seq: nextSeq++, key: key);
  }
}

class ChainException implements Exception {
  ChainException(this.message);
  final String message;
  @override
  String toString() => 'ChainException: $message';
}

/// Receiving side. Keeps up to [maxSkipped] message keys for [skipTtl] so out-of-order bundles still decrypt (8.2).
class RecvChain {
  RecvChain._(this._chain, this._next);
  static const maxSkipped = 2000;
  static const skipTtl = Duration(days: 7);

  Uint8List _chain;
  int _next;
  final Map<int, ({Uint8List key, DateTime at})> _skipped = {};

  static Future<RecvChain> start(List<int> root, {int firstSeq = 1}) async => RecvChain._(await _chainStart(root), firstSeq);

  int get nextExpected => _next;
  int get skippedCount => _skipped.length;

  /// Returns the key for [seq] exactly once. A replayed or too-old sequence throws.
  Future<Uint8List> keyFor(int seq, DateTime now) async {
    final held = _skipped.remove(seq);
    if (held != null) return held.key;
    if (seq < _next) throw ChainException('replayed or expired sequence $seq');
    if (seq - _next > maxSkipped) throw ChainException('gap of ${seq - _next} exceeds $maxSkipped');
    while (_next < seq) {
      _skipped[_next] = (key: await Prim.hmac(_chain, [0x01]), at: now);
      _advance(await Prim.hmac(_chain, [0x02]));
      _next++;
      if (_skipped.length > maxSkipped) _skipped.remove(_skipped.keys.first);
    }
    final key = await Prim.hmac(_chain, [0x01]);
    _advance(await Prim.hmac(_chain, [0x02]));
    _next++;
    return key;
  }

  /// Like [keyFor], but changes nothing until the returned commit is called: the caller checks the key opens the
  /// bundle first. Lets a receiver try a fresh chain (the sender's app restarted) without spoiling the current one.
  Future<({Uint8List key, void Function() commit})> peek(int seq, DateTime now) async {
    final held = _skipped[seq];
    if (held != null) return (key: held.key, commit: () => _skipped.remove(seq));
    if (seq < _next) throw ChainException('replayed or expired sequence $seq');
    if (seq - _next > maxSkipped) throw ChainException('gap of ${seq - _next} exceeds $maxSkipped');
    var chain = _chain;
    final skipped = <int, Uint8List>{};
    for (var n = _next; n < seq; n++) {
      skipped[n] = await Prim.hmac(chain, [0x01]);
      chain = await Prim.hmac(chain, [0x02]);
    }
    final key = await Prim.hmac(chain, [0x01]);
    final after = await Prim.hmac(chain, [0x02]);
    return (
      key: key,
      commit: () {
        for (final e in skipped.entries) {
          _skipped[e.key] = (key: e.value, at: now);
          if (_skipped.length > maxSkipped) _skipped.remove(_skipped.keys.first);
        }
        _advance(after);
        _next = seq + 1;
      },
    );
  }

  void _advance(Uint8List n) {
    zero(_chain);
    _chain = n;
  }

  void prune(DateTime now) => _skipped.removeWhere((_, v) => now.difference(v.at) > skipTtl);
}

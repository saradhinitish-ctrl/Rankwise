import 'dart:convert';
import 'dart:io' show ZLibCodec;
import 'dart:typed_data';
import 'bytes.dart';
import 'primitives.dart';

/// A bundle is one or more message records sent within 120 ms: compressed, padded to a multiple of 64 bytes,
/// then encrypted once per recipient device with ChaCha20-Poly1305 (8.3).
/// Wire format: version(1) | seq(8, big endian) | ciphertext || tag.
class Bundle {
  static const version = 1;

  static Uint8List _aad(String pid, String sender, String recipient, int seq) =>
      lp([utf8.encode(pid), utf8.encode(sender), utf8.encode(recipient), be64(seq)]);

  /// Pads (length-prefix, then zeros) so ciphertext size reveals only a 64-byte bucket.
  static Uint8List pad(List<int> data) {
    final framed = concat([be32(data.length), data]);
    final target = ((framed.length + 63) ~/ 64) * 64;
    final out = Uint8List(target)..setRange(0, framed.length, framed);
    return out;
  }

  static Uint8List unpad(List<int> padded) {
    if (padded.length < 4) throw const FormatException('bundle too short');
    final n = ByteData.sublistView(u8(padded)).getUint32(0);
    if (4 + n > padded.length) throw const FormatException('bundle length invalid');
    return u8(padded.sublist(4, 4 + n));
  }

  static Future<(Uint8List key, Uint8List nonce)> _keyNonce(List<int> messageKey) async {
    final k = await Prim.hkdf(messageKey, info: utf8.encode('rankwise-bundle-key'));
    final n = await Prim.hkdf(messageKey, info: utf8.encode('rankwise-bundle-nonce'), length: 12);
    return (k, n);
  }

  static Future<Uint8List> seal({
    required List<int> messageKey,
    required int seq,
    required String pid,
    required String sender,
    required String recipient,
    required List<int> records,
  }) async {
    final compressed = ZLibCodec(level: 6).encode(records);
    final (k, n) = await _keyNonce(messageKey);
    final sealed = await Prim.seal(k, n, pad(compressed), aad: _aad(pid, sender, recipient, seq));
    return concat([[version], be64(seq), sealed]);
  }

  static int seqOf(List<int> envelope) {
    if (envelope.length < 9 + 16 || envelope[0] != version) throw const FormatException('bad bundle envelope');
    return ByteData.sublistView(u8(envelope)).getUint64(1);
  }

  /// Throws if the envelope was altered, or sealed for another pair, sender, recipient or sequence.
  static Future<Uint8List> open({
    required List<int> messageKey,
    required List<int> envelope,
    required String pid,
    required String sender,
    required String recipient,
  }) async {
    final seq = seqOf(envelope);
    final (k, n) = await _keyNonce(messageKey);
    final padded = await Prim.open(k, n, envelope.sublist(9), aad: _aad(pid, sender, recipient, seq));
    return u8(ZLibCodec().decode(unpad(padded)));
  }
}

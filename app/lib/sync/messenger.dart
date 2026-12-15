import 'dart:math';
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import '../crypto/bundle.dart';
import '../crypto/bytes.dart';
import '../crypto/identity.dart';
import '../crypto/primitives.dart';
import '../crypto/session.dart';
import 'rtdb.dart';
import 'store.dart';
import '../health/health.dart';

/// A device we exchange bundles with: its Firebase uid (mailbox name), device id and X25519 public key.
class Peer {
  const Peer({required this.uid, required this.deviceId, required this.agreePublic});
  final String uid, deviceId;
  final Uint8List agreePublic;
}

/// Counters the Health page reads (24). Codes only, never content.
class SyncStats {
  int sent = 0, received = 0, duplicates = 0, decryptFailures = 0, deleted = 0, events = 0, drainErrors = 0;
  String? lastError;
  DateTime? lastEventAt, lastDrainAt;
}

/// Mailbox delivery (9.4): one multi-path write per bundle puts it into every recipient mailbox; each device listens
/// only to its own mailbox, writes what it gets into the local store in order, then deletes the delivered children.
class Messenger {
  Messenger({required this.db, required this.pid, required this.selfUid, required this.keys, required this.peers, required this.store, DateTime Function()? clock})
      : _now = clock ?? DateTime.now;

  final Rtdb db;
  final String pid, selfUid;
  final DeviceKeys keys;
  final List<Peer> peers;
  final RecordStore store;
  final DateTime Function() _now;
  final SyncStats stats = SyncStats();

  /// Where delivery problems are recorded (24): codes and numbers only.
  Health? health;

  final Map<String, SendChain> _tx = {};
  /// Receiving chains per sending device, newest first. A sender whose app restarted starts a fresh chain; the
  /// older ones are kept a while for its bundles still on the way.
  final Map<String, List<RecvChain>> _rx = {};
  static const _keepChains = 4;
  Future<void> _sending = Future.value();
  final Set<String> _seen = {};
  final Set<String> _toDelete = {};
  StreamSubscription<dynamic>? _sub;
  Future<void> _queue = Future.value();
  Future<void>? _deleting;
  int _idx = 0;
  void Function(Msg)? onMessage;

  Future<SendChain> _sendChain(Peer p) async => _tx[p.deviceId] ??= await SendChain.start(await _root(keys.deviceId, p.deviceId, p.agreePublic));

  /// Opens one bundle from [senderDevice]: with the current chain, an older one, or a fresh one when the sender's app
  /// was restarted (its chain starts again at 1). Only a chain whose key actually opens the bundle moves forward.
  Future<List<int>> _open(String senderDevice, Uint8List senderAgree, List<int> env) async {
    final chains = _rx[senderDevice] ??= [];
    final seq = Bundle.seqOf(env);
    final now = _now();
    Future<List<int>?> attempt(RecvChain c) async {
      try {
        final k = await c.peek(seq, now);
        final plain = await Bundle.open(messageKey: k.key, envelope: env, pid: pid, sender: senderDevice, recipient: keys.deviceId);
        k.commit();
        return plain;
      } catch (_) {
        return null;
      }
    }

    for (final c in chains) {
      final p = await attempt(c);
      if (p != null) return p;
    }
    final fresh = await RecvChain.start(await _root(senderDevice, keys.deviceId, senderAgree));
    final p = await attempt(fresh);
    if (p == null) throw ChainException('no chain opens sequence $seq');
    chains.insert(0, fresh);
    if (chains.length > _keepChains) chains.removeLast();
    return p;
  }

  Future<Uint8List> _root(String sender, String recipient, List<int> theirAgree) async =>
      pairRoot(staticShared: await Prim.xShared(keys.agreement, theirAgree), pid: pid, sender: sender, recipient: recipient);

  /// Sends several texts as one bundle to every peer. Returns the local copies (optimistic, shown immediately).
  /// Bundles to the devices in [ping] carry the `g` flag: a new line a locked device may announce (14.4).
  ///
  /// Sends run one at a time: each takes the next key of every chain and its relay slot in order, so bundles sent at
  /// the same moment (lines, call signals, health) never share or reorder a key.
  Future<List<Msg>> send(List<String> texts, {List<Peer>? to, Set<String> ping = const {}}) {
    final run = _sending.catchError((_) {}).then((_) => _send(texts, to: to, ping: ping));
    _sending = run;
    return run;
  }

  Future<List<Msg>> _send(List<String> texts, {List<Peer>? to, Set<String> ping = const {}}) async {
    final ts = _now().millisecondsSinceEpoch;
    final msgs = [for (final t in texts) Msg(id: '${keys.deviceId}-${ts.toRadixString(36)}-${_idx.toRadixString(36)}-${Rtdb.pushId().substring(8)}', sender: keys.deviceId, ts: ts, idx: _idx++, text: t)];
    for (final m in msgs) {
      store.insert(m);
    }
    final records = utf8.encode(jsonEncode([for (final m in msgs) m.toJson()]));
    final writes = <String, Object?>{};
    for (final p in to ?? peers) {
      final chain = await _sendChain(p);
      final k = await chain.next();
      final env = await Bundle.seal(messageKey: k.key, seq: k.seq, pid: pid, sender: keys.deviceId, recipient: p.deviceId, records: records);
      writes['p/$pid/m/${p.uid}/${Rtdb.pushId()}'] = {'b': base64.encode(lp([utf8.encode(keys.deviceId), env])), 't': serverTimestamp, if (ping.contains(p.deviceId)) 'g': true};
    }
    await db.multi(writes);
    stats.sent += msgs.length;
    return msgs;
  }

  /// Start listening on this device's mailbox only (never on history, 18.2).
  void start() {
    _sub = db.stream('p/$pid/m/$selfUid').listen((tree) {
      stats.events++;
      stats.lastEventAt = DateTime.now();
      _queue = _queue.then((_) => _drain(tree)).catchError((Object e) {
        stats.drainErrors++;
        stats.lastError = e.toString();
        health?.report(HCode.dlv002, level: Level.amber, ctx: {'count': stats.drainErrors});
      });
    });
  }

  Future<void> stop() async {
    await _sub?.cancel();
    await flush();
  }

  /// Wait until every snapshot seen so far is drained and its deletes have been attempted.
  Future<void> flush() async {
    await _queue;
    await _deleting;
  }

  Future<void> _drain(dynamic tree) async {
    stats.lastDrainAt = DateTime.now();
    if (tree is! Map) return;
    _kickDelete();
    final keysSorted = tree.keys.cast<String>().where((k) => !_seen.contains(k)).toList()..sort();
    if (keysSorted.isEmpty) return;
    final processed = <String>[];
    final fresh = <Msg>[];
    var lag = 0;
    final failedBefore = stats.decryptFailures;
    for (final k in keysSorted) {
      final rec = tree[k];
      final sent = rec is Map ? rec['t'] : null;
      if (sent is int) lag = max(lag, _now().millisecondsSinceEpoch - sent);
      try {
        final f = unlp(base64.decode((rec as Map)['b'] as String));
        final senderDevice = utf8.decode(f[0]);
        final peer = peers.firstWhere((p) => p.deviceId == senderDevice); // an unlinked device's bundles fail here
        final env = f[1];
        final plain = await _open(senderDevice, peer.agreePublic, env);
        for (final j in jsonDecode(utf8.decode(plain)) as List) {
          final m = Msg.fromJson(j as Map<String, dynamic>);
          if (store.insert(m)) {
            fresh.add(m);
            stats.received++;
          } else {
            stats.duplicates++;
          }
        }
      } catch (_) {
        // A bundle we can never read (DEC-003) or a replay: counted, then removed so the mailbox cannot jam.
        stats.decryptFailures++;
      }
      processed.add(k);
    }
    // Local store is written first, then the delivered children are deleted in one multi-path write (9.4).
    _seen.addAll(processed);
    _toDelete.addAll(processed);
    for (final m in fresh) {
      onMessage?.call(m);
    }
    _kickDelete();
    final h = health;
    if (h != null) {
      // 24.2: delivered within 5 s is green, 5 to 60 s amber, over 60 s red.
      if (lag > 60000) {
        h.report(HCode.dlv002, level: Level.red, ctx: {'lagMs': lag});
      } else if (lag > 5000) {
        h.report(HCode.dlv002, level: Level.amber, ctx: {'lagMs': lag});
      } else {
        h.ok(Part.delivery);
      }
      if (stats.decryptFailures > failedBefore) h.report(HCode.dec003, ctx: {'count': stats.decryptFailures - failedBefore});
    }
  }

  /// Deletes run beside the drain, one request at a time, each taking everything delivered so far: reading the
  /// mailbox never waits on a delete round trip. A failed delete is retried on the next event; the bundle is
  /// already stored and remembered, so it is never re-applied.
  void _kickDelete() {
    if (_deleting != null || _toDelete.isEmpty) return;
    _deleting = () async {
      try {
        while (_toDelete.isNotEmpty) {
          final batch = _toDelete.toList();
          await db.multi({for (final k in batch) 'p/$pid/m/$selfUid/$k': null});
          _toDelete.removeAll(batch);
          stats.deleted += batch.length;
        }
      } catch (e) {
        stats.drainErrors++;
        stats.lastError = e.toString();
        health?.report(HCode.dlv002, level: Level.amber, ctx: {'count': stats.drainErrors});
      } finally {
        _deleting = null;
      }
    }();
  }
}

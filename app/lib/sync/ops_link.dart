import 'dart:async';
import 'dart:convert';

import '../margin/shared_desk.dart';
import '../margin/keepsakes.dart';
import '../margin/thread.dart';
import '../margin/together.dart';
import 'messenger.dart';
import 'store.dart';

/// Carries a [Thread]'s ops over the encrypted mailbox relay (9.4).
///
/// Each push is one bundle to every linked device of both people. What arrives from the other person goes to the
/// thread as theirs; what arrives from my own other devices mirrors as mine (10.2). A newly linked device of mine
/// is sent the history once.
class OpsLink implements Link {
  OpsLink(this.messenger, {required Set<String> ownDevices}) : _own = ownDevices {
    messenger.onMessage = _arrived;
  }

  final Messenger messenger;
  final Set<String> _own;
  Thread? thread;
  SharedDesk? desk;
  Keepsakes? keepsakes;
  void Function(List<Map<String, Object?>>)? _handler;

  /// My own devices' ids, this one included. Updated when the device list changes.
  Set<String> get ownDevices => _own;

  @override
  set onOps(void Function(List<Map<String, Object?>> ops) handler) => _handler = handler;

  @override
  Future<void> push(List<Map<String, Object?>> ops) async {
    // Stars are private (11.19): they go to my own devices only.
    // So are scheduled lines until they are sent (11.27), and the keys of my sealed letters.
    bool own(Map<String, Object?> o) => const {'sr', 'sc', 'scx', ...Keepsakes.ownOnly}.contains(o['o']);
    final mineOnly = [for (final o in ops) if (own(o)) o];
    final shared = [for (final o in ops) if (!own(o)) o];
    if (mineOnly.isNotEmpty) {
      final own = [for (final p in messenger.peers) if (_own.contains(p.deviceId)) p];
      if (own.isNotEmpty) await messenger.send([jsonEncode({'ops': mineOnly})], to: own);
    }
    if (shared.isEmpty) return;
    // Only a new line from me may ping the other person's devices; edits, reactions and reads never do.
    final fresh = shared.any((o) => o['o'] == 't');
    await messenger.send([jsonEncode({'ops': shared})],
        ping: fresh ? {for (final p in messenger.peers) if (!_own.contains(p.deviceId)) p.deviceId} : const {});
  }

  /// Sends this device's history to one new device: mine (10.2), or the other person's restored one (17A.2),
  /// in which case it is marked to be read the other way round.
  Future<void> sendHistory(Peer to) async {
    final t = thread;
    if (t == null) return;
    final theirs = !_own.contains(to.deviceId);
    final ks = theirs ? null : keepsakes?.history(); // highlights, countdown and letters go to my own new devices
    await messenger.send([jsonEncode({'hist': t.history(), if (theirs) 'flip': true, 'ks': ?ks})], to: [to]);
    final d = desk;
    if (d != null) await messenger.send([jsonEncode({'tbh': d.snapshot(), if (theirs) 'flip': true})], to: [to]);
  }

  /// Health summaries from the other devices (24.4).
  void Function(Object? summary)? onHealth;

  /// Sends this device's health summary to every linked device (about 1 KB, codes and numbers only).
  Future<void> sendHealth(Map<String, Object?> summary) => messenger.send([jsonEncode({'hs': summary})]);

  /// Call signals (15): set by the session, given the signal, the sending device and its send time.
  void Function(Map<String, Object?> signal, String from, DateTime sentAt)? onCall;

  /// Sends one call signal to one device, or to every linked device. [ping] lets the other person's locked phones
  /// announce it like a new line (14.4).
  Future<void> sendCall(Map<String, Object?> signal, {String? to, bool ping = false}) async {
    final peers = to == null ? null : [for (final p in messenger.peers) if (p.deviceId == to) p];
    if (peers != null && peers.isEmpty) return;
    await messenger.send([jsonEncode({'cl': signal})],
        to: peers, ping: ping ? {for (final p in messenger.peers) if (!_own.contains(p.deviceId)) p.deviceId} : const {});
  }

  /// The round-2 rituals (mood, good night, daily question, page, focus pulse, capture notices) ride beside the ops.
  late final ExtraLink extra = _Extra(this);
  /// Silent SOS: the other person's signal keys, as they arrive (device id, key).
  void Function(String deviceId, String key)? onBeaconKey;

  /// Gives my signal key to the other person's devices only (never to my own: they never receive my signals).
  Future<void> sendBeaconKey(String deviceId, String key) async {
    final theirs = [for (final p in messenger.peers) if (!_own.contains(p.deviceId)) p];
    if (theirs.isEmpty) return;
    await messenger.send([jsonEncode({'bk': {'d': deviceId, 'k': key}})], to: theirs);
  }

  /// Set while this device waits for a restored history from the other person.
  bool acceptTheirHistory = false;
  bool _takeTheirDesk = false;

  void _arrived(Msg m) {
    final Map<String, dynamic> body;
    try {
      body = jsonDecode(m.text) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    final own = _own.contains(m.sender);
    final ops = body['ops'];
    if (ops is List) {
      final list = [for (final o in ops) (o as Map).cast<String, Object?>()];
      if (own) {
        thread?.receiveOwn(list);
      } else {
        _handler?.call(list);
      }
    }
    final rt = body['rt'];
    if (rt is List) (extra as _Extra)._handler?.call([for (final o in rt) (o as Map).cast<String, Object?>()], own);
    final cl = body['cl'];
    if (cl is Map) onCall?.call(cl.cast<String, Object?>(), m.sender, DateTime.fromMillisecondsSinceEpoch(m.ts));
    if (body.containsKey('hs')) onHealth?.call(body['hs']);
    final tbh = body['tbh'];
    if (tbh is String && own) desk?.mergeSnapshot(tbh);
    if (tbh is String && !own && body['flip'] == true && (acceptTheirHistory || _takeTheirDesk)) {
      desk?.mergeSnapshot(tbh, flip: true);
      _takeTheirDesk = false;
    }
    final bk = body['bk'];
    if (bk is Map && !own && bk['d'] == m.sender && bk['k'] is String) onBeaconKey?.call(m.sender, bk['k'] as String);
    final hist = body['hist'];
    if (hist is String && own) thread?.mergeSnapshot(hist);
    final ks = body['ks'];
    if (ks is String && own) unawaited(keepsakes?.merge(ks));
    if (hist is String && !own && body['flip'] == true && acceptTheirHistory) {
      thread?.mergeSnapshot(hist, flip: true);
      acceptTheirHistory = false;
      _takeTheirDesk = true; // the desk follows the history in its own bundle
    }
  }
}

class _Extra implements ExtraLink {
  _Extra(this.l);
  final OpsLink l;
  void Function(List<Map<String, Object?>>, bool)? _handler;

  @override
  set onOps(void Function(List<Map<String, Object?>> ops, bool own) handler) => _handler = handler;

  /// Every linked device. Only a good night or a daily answer may ping the other person's locked devices.
  @override
  Future<void> push(List<Map<String, Object?>> ops, {bool ping = false}) => l.messenger.send([jsonEncode({'rt': ops})],
      ping: ping ? {for (final p in l.messenger.peers) if (!l.ownDevices.contains(p.deviceId)) p.deviceId} : const {});
}

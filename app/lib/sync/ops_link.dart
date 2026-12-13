import 'dart:async';
import 'dart:convert';

import '../margin/thread.dart';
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
  void Function(List<Map<String, Object?>>)? _handler;

  /// My own devices' ids, this one included. Updated when the device list changes.
  Set<String> get ownDevices => _own;

  @override
  set onOps(void Function(List<Map<String, Object?>> ops) handler) => _handler = handler;

  @override
  Future<void> push(List<Map<String, Object?>> ops) async {
    // Only a new line from me may ping the other person's devices; edits, reactions and reads never do.
    final fresh = ops.any((o) => o['o'] == 't');
    await messenger.send([jsonEncode({'ops': ops})],
        ping: fresh ? {for (final p in messenger.peers) if (!_own.contains(p.deviceId)) p.deviceId} : const {});
  }

  /// Sends this device's history to one new device: mine (10.2), or the other person's restored one (17A.2),
  /// in which case it is marked to be read the other way round.
  Future<void> sendHistory(Peer to) async {
    final t = thread;
    if (t == null) return;
    final theirs = !_own.contains(to.deviceId);
    await messenger.send([jsonEncode({'hist': t.history(), if (theirs) 'flip': true})], to: [to]);
  }

  /// Health summaries from the other devices (24.4).
  void Function(Object? summary)? onHealth;

  /// Sends this device's health summary to every linked device (about 1 KB, codes and numbers only).
  Future<void> sendHealth(Map<String, Object?> summary) => messenger.send([jsonEncode({'hs': summary})]);

  /// Set while this device waits for a restored history from the other person.
  bool acceptTheirHistory = false;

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
    if (body.containsKey('hs')) onHealth?.call(body['hs']);
    final hist = body['hist'];
    if (hist is String && own) thread?.mergeSnapshot(hist);
    if (hist is String && !own && body['flip'] == true && acceptTheirHistory) {
      thread?.mergeSnapshot(hist, flip: true);
      acceptTheirHistory = false;
    }
  }
}

import 'dart:async';

import 'package:flutter/foundation.dart';

import 'signals.dart';

/// Presence without words (Kira, 15 Dec; states from 11.13). While the notes are open this device writes a
/// heartbeat to its own `/p/{pid}/o/{uid}` node (`{s, t: server time}`), and reads the pair's presence nodes to
/// light a small lamp when the other person has theirs open. Only the state number and a time ever leave the
/// device, as the rules allow; nothing presence-related shows outside the notes.
///
/// REST has no onDisconnect, so a device that stops beating reads as offline after [PresenceModel.staleAfter];
/// closing the notes writes offline at once.
class PresenceBeat {
  PresenceBeat({
    required this.write,
    required this.read,
    required this.myUid,
    required this.isMine,
    this.beatEvery = const Duration(seconds: 25),
    this.lookEvery = const Duration(seconds: 10),
    DateTime Function()? clock,
  }) : _now = clock ?? DateTime.now;

  /// Writes this device's node; the caller adds the server timestamp.
  final Future<void> Function(int state) write;

  /// Reads every device's node: uid → {s, t}.
  final Future<Map<String, Object?>?> Function() read;
  final String myUid;

  /// True for uids of my own devices (theirs light the lamp, mine never do).
  final bool Function(String uid) isMine;
  final Duration beatEvery, lookEvery;
  final DateTime Function() _now;

  /// The other person's highest state across their devices.
  final ValueNotifier<Presence> theirs = ValueNotifier(Presence.offline);
  DateTime? theirLastSeen;

  Presence _mine = Presence.inChat;
  Timer? _beat, _look;
  bool _stopped = false;

  /// Local time minus server time, learned from my own node; keeps "stale" honest on a Mac with a wrong clock.
  Duration skew = Duration.zero;
  DateTime? _wroteAt;
  int writes = 0, reads = 0;

  Future<void> start() async {
    _stopped = false;
    await _send();
    await look();
    _beat = Timer.periodic(beatEvery, (_) => unawaited(_send()));
    _look = Timer.periodic(lookEvery, (_) => unawaited(look()));
  }

  /// In the notes with the window active (2) or open but in the background (1). Written only when it changes.
  void set(Presence p) {
    if (p == _mine || _stopped) return;
    _mine = p;
    unawaited(_send());
  }

  Future<void> _send() async {
    if (_stopped) return;
    try {
      _wroteAt = _now();
      writes++;
      await write(_mine.index.clamp(0, 2));
    } catch (_) {}
  }

  /// One read of the pair's presence nodes.
  Future<void> look() async {
    if (_stopped) return;
    Map<String, Object?>? all;
    try {
      all = await read();
      reads++;
    } catch (_) {
      return;
    }
    if (all == null || _stopped) return;
    final now = _now();
    final mine = all[myUid];
    if (mine is Map && mine['t'] is int && _wroteAt != null) {
      // My node's server time against when I wrote it: the gap is clock skew (plus one trip, which is small).
      final server = DateTime.fromMillisecondsSinceEpoch(mine['t'] as int);
      if (now.difference(_wroteAt!) < const Duration(seconds: 30)) skew = _wroteAt!.difference(server);
    }
    final devices = <DevicePresence>[];
    for (final e in all.entries) {
      if (e.key == myUid || isMine(e.key)) continue;
      final v = e.value;
      if (v is! Map || v['s'] is! int || v['t'] is! int) continue;
      devices.add(DevicePresence(state: Presence.values[(v['s'] as int).clamp(0, 2)], at: DateTime.fromMillisecondsSinceEpoch(v['t'] as int).add(skew)));
    }
    theirs.value = PresenceModel.effective(devices, now);
    theirLastSeen = PresenceModel.lastSeen(devices);
  }

  /// Notes closed (lock, quick hide, panic): offline at once, then quiet.
  Future<void> stop() async {
    if (_stopped) return;
    _beat?.cancel();
    _look?.cancel();
    try {
      await write(0);
    } catch (_) {}
    _stopped = true;
  }

  void dispose() {
    _beat?.cancel();
    _look?.cancel();
    _stopped = true;
    theirs.dispose();
  }
}

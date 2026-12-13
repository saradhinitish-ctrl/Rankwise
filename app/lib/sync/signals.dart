import '../margin/words.g.dart';
import 'dart:math';

/// Receipt cursors (9.5): "delivered up to seq N" and "read up to seq N" per sender device, written at most once every
/// 2 s. One cursor covers thousands of messages, so receipts cost almost nothing.
class CursorWriter {
  CursorWriter({required this.write, this.minInterval = const Duration(seconds: 2)});
  final Future<void> Function(Map<String, Object?> cursors) write;
  final Duration minInterval;
  final Map<String, ({int d, int r})> _cursors = {};
  DateTime? _lastWrite;
  bool _dirty = false;
  int writes = 0;

  void markDelivered(String sender, int seq) => _bump(sender, d: seq);
  void markRead(String sender, int seq) => _bump(sender, r: seq);

  void _bump(String sender, {int? d, int? r}) {
    final cur = _cursors[sender] ?? (d: 0, r: 0);
    final next = (d: max(cur.d, d ?? 0), r: max(cur.r, r ?? 0));
    if (next.d != cur.d || next.r != cur.r) {
      _cursors[sender] = next;
      _dirty = true;
    }
  }

  /// Call from a timer or after each batch. Writes only if something changed and [minInterval] has passed.
  Future<bool> flushIfDue(DateTime now) async {
    if (!_dirty) return false;
    if (_lastWrite != null && now.difference(_lastWrite!) < minInterval) return false;
    _lastWrite = now;
    _dirty = false;
    writes++;
    await write({'snd': {for (final e in _cursors.entries) e.key: {'d': e.value.d, 'r': e.value.r}}});
    return true;
  }
}

/// Four presence states (11.13), the highest across a person's devices wins.
enum Presence { offline, online, inChat, typing }

class DevicePresence {
  const DevicePresence({required this.state, required this.at, this.typingAt});
  final Presence state;
  final DateTime at; // server time of the last heartbeat
  final DateTime? typingAt;
}

class PresenceModel {
  /// REST has no onDisconnect (section 3), so presence is a heartbeat: a device that has not written for [staleAfter] is offline.
  static const staleAfter = Duration(seconds: 60);
  static const typingWindow = Duration(seconds: 6);

  static Presence effective(Iterable<DevicePresence> devices, DateTime now) {
    var best = Presence.offline;
    for (final d in devices) {
      var s = now.difference(d.at) > staleAfter ? Presence.offline : d.state;
      if (d.typingAt != null && now.difference(d.typingAt!) < typingWindow) s = Presence.typing;
      if (s.index > best.index) best = s;
    }
    return best;
  }

  /// Most recent time any device left state 1 or higher, i.e. its last heartbeat.
  static DateTime? lastSeen(Iterable<DevicePresence> devices) {
    DateTime? t;
    for (final d in devices) {
      if (d.state != Presence.offline && (t == null || d.at.isAfter(t))) t = d.at;
    }
    return t;
  }

  static String subtitle(Presence p, DateTime? lastSeen, DateTime now) {
    switch (p) {
      case Presence.typing:
        return 'typing…';
      case Presence.inChat:
        return W.inChat;
      case Presence.online:
        return 'online';
      case Presence.offline:
        if (lastSeen == null) return '';
        final d0 = DateTime(now.year, now.month, now.day);
        final s0 = DateTime(lastSeen.year, lastSeen.month, lastSeen.day);
        final days = d0.difference(s0).inDays;
        final h = lastSeen.hour % 12 == 0 ? 12 : lastSeen.hour % 12;
        final time = '$h:${lastSeen.minute.toString().padLeft(2, '0')} ${lastSeen.hour < 12 ? 'am' : 'pm'}';
        if (days == 0) return 'last seen today at $time';
        if (days == 1) return 'last seen yesterday at $time';
        const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
        return 'last seen ${lastSeen.day} ${m[lastSeen.month - 1]} at $time';
    }
  }
}

/// Typing heartbeat sender: at most one write every 3 s while typing continues; stops after 5 s without keystrokes.
class TypingSender {
  TypingSender({required this.write});
  final Future<void> Function(bool typing) write;
  DateTime? _lastWrite, _lastKey;
  bool _on = false;

  Future<void> keystroke(DateTime now) async {
    _lastKey = now;
    if (!_on || now.difference(_lastWrite!) >= const Duration(seconds: 3)) {
      _on = true;
      _lastWrite = now;
      await write(true);
    }
  }

  /// Send, clear composer, lock, quick hide: typing ends at once.
  Future<void> stop() async {
    if (_on) {
      _on = false;
      await write(false);
    }
  }

  Future<void> tick(DateTime now) async {
    if (_on && now.difference(_lastKey!) >= const Duration(seconds: 5)) await stop();
  }
}

/// Free-plan budget (9.8): 10 GB a month. Counts bytes downloaded by every device (shared in the cursor nodes),
/// plus a 10% margin, resets on the 1st in Pacific time (Firebase's billing cycle).
enum SaverLevel { normal, saver, textOnly, lockdown }

class UsageMeter {
  UsageMeter({this.limitBytes = 10 * 1024 * 1024 * 1024, this.margin = 0.10});
  final int limitBytes;
  final double margin;

  /// Pacific offset in hours for a UTC instant (US rules: second Sunday of March 02:00 to first Sunday of November 02:00).
  static int pacificOffsetHours(DateTime utc) {
    DateTime nthSunday(int year, int month, int n) {
      var d = DateTime.utc(year, month, 1);
      d = d.add(Duration(days: (7 - d.weekday % 7) % 7)); // first Sunday
      return d.add(Duration(days: 7 * (n - 1)));
    }

    final start = nthSunday(utc.year, 3, 2).add(const Duration(hours: 10)); // 02:00 PST = 10:00 UTC
    final end = nthSunday(utc.year, 11, 1).add(const Duration(hours: 9)); // 02:00 PDT = 09:00 UTC
    return (utc.isBefore(start) || !utc.isBefore(end)) ? -8 : -7;
  }

  /// "2026-12" style key; the counter resets when this changes.
  static String monthKey(DateTime utc) {
    final p = utc.toUtc().add(Duration(hours: pacificOffsetHours(utc.toUtc())));
    return '${p.year}-${p.month.toString().padLeft(2, '0')}';
  }

  double fraction(int totalBytesAllDevices) => min(1.0, totalBytesAllDevices * (1 + margin) / limitBytes);

  SaverLevel level(int totalBytesAllDevices) {
    final f = totalBytesAllDevices * (1 + margin) / limitBytes;
    if (f >= 0.98) return SaverLevel.lockdown;
    if (f >= 0.95) return SaverLevel.textOnly;
    if (f >= 0.80) return SaverLevel.saver;
    return SaverLevel.normal;
  }
}

/// What the relay may carry at each level (9.8). Direct mode is never restricted.
class SaverPolicy {
  const SaverPolicy(this.level);
  final SaverLevel level;
  Duration get receiptInterval => level == SaverLevel.normal ? const Duration(seconds: 2) : const Duration(seconds: 10);
  bool get typingOverRelay => level == SaverLevel.normal;
  bool get textOverRelay => level != SaverLevel.lockdown;
  int get maxRelayPhotoBytes => switch (level) { SaverLevel.normal => 1 << 30, SaverLevel.saver => 150 * 1024, _ => 0 };
  bool get videoOverRelay => level == SaverLevel.normal;
  bool get pairingAndWipeOverRelay => true; // always: the wipe must never be blocked
}

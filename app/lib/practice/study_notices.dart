import 'dart:async';

import 'package:flutter/foundation.dart';

import 'reminders.dart';

/// The OS side: one channel "Study reminders", thread "Study", the bundled chime, no title, no badge (14.1, 14.3).
abstract interface class NoticeSink {
  Future<void> show(int id, String text, String route);
  Future<void> cancel(int id);
}

/// Decides when Rankwise shows a notification and what it says. Real reminders come at the chosen time; pings come
/// one per burst, carry the cue term, and are taken back when the line is read anywhere, when the private area
/// opens, and after 30 minutes at the latest (14.3).
class StudyNotices {
  StudyNotices({required this.sink, required this.writer, required this.facts, required this.loadMemory, required this.saveMemory, DateTime Function()? clock})
      : _now = clock ?? DateTime.now;

  final NoticeSink sink;
  final ReminderWriter writer;
  final Future<ReminderFacts> Function() facts;
  final Future<ReminderMemory> Function() loadMemory;
  final Future<void> Function(ReminderMemory) saveMemory;
  final DateTime Function() _now;

  static const studyId = 1;
  static const pingIdBase = 100;
  static const pingLife = Duration(minutes: 30);

  final PingGate gate = PingGate();
  CueTerm? cue;
  bool pingHere = true;
  bool _open = false;
  final Map<int, Timer> _pings = {};
  int _n = 0;

  /// Tapped notifications: the route of the Practice screen to open.
  final ValueNotifier<String?> opened = ValueNotifier(null);

  /// Ping ids currently on screen (for tests and the Health page).
  Iterable<int> get activePings => _pings.keys;

  /// While the private area is open on this device nothing pings, and opening it takes back every ping.
  bool get privateOpen => _open;
  set privateOpen(bool v) {
    _open = v;
    if (v) unawaited(clearPings());
  }

  /// A new line from the other person reached this device's mailbox.
  Future<void> arrival(DateTime at) async {
    final allowed = gate.arrive(at); // always fed, so a burst read while open still counts as one burst
    final c = cue;
    if (!allowed || _open || !pingHere || c == null) return;
    final mem = await loadMemory();
    final r = writer.ping(await facts(), _now(), mem, c);
    await saveMemory(mem);
    final id = pingIdBase + (_n++ % 50);
    await sink.show(id, r.text, r.route);
    _pings[id]?.cancel();
    _pings[id] = Timer(pingLife, () => unawaited(_take(id)));
  }

  /// Read on one of my other devices, or opened here.
  Future<void> clearPings() async {
    for (final id in _pings.keys.toList()) {
      await _take(id);
    }
  }

  Future<void> _take(int id) async {
    _pings.remove(id)?.cancel();
    await sink.cancel(id);
  }

  /// A real study reminder (the daily one at the chosen time). Never contains the cue term.
  Future<Reminder?> study() async {
    final mem = await loadMemory();
    final r = writer.study(await facts(), _now(), mem, cue: cue);
    if (r == null) return null;
    await saveMemory(mem);
    await sink.show(studyId, r.text, r.route);
    return r;
  }

  void tapped(String? route) {
    if (route != null && route.isNotEmpty) opened.value = route;
  }

  void dispose() {
    for (final t in _pings.values) {
      t.cancel();
    }
    _pings.clear();
  }
}

/// Fires the daily study reminder at the chosen minute of the day, once per day, while the app runs (14.2, 14.4).
class ReminderClock {
  ReminderClock({required this.fire, required this.minuteOfDay, required this.lastDay, required this.saveLastDay, DateTime Function()? clock})
      : _now = clock ?? DateTime.now;
  final Future<void> Function() fire;
  final Future<int?> Function() minuteOfDay; // null: reminders off
  int? lastDay;
  final Future<void> Function(int day) saveLastDay;
  final DateTime Function() _now;
  Timer? _t;

  void start() {
    _t?.cancel();
    _t = Timer.periodic(const Duration(seconds: 30), (_) => unawaited(tick()));
  }

  Future<void> tick() async {
    final m = await minuteOfDay();
    if (m == null) return;
    final now = _now();
    final day = DateTime.utc(now.year, now.month, now.day).millisecondsSinceEpoch ~/ 86400000;
    if (lastDay == day || now.hour * 60 + now.minute < m) return;
    lastDay = day;
    await saveLastDay(day);
    await fire();
  }

  void stop() => _t?.cancel();
}

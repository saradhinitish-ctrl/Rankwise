import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'progress.dart';

/// The desk card (Mac): a small JEE countdown that sits on the desktop, behind app windows. It shows the days to the exam,
/// today's questions against the daily goal and the streak, and nothing else.
///
/// Its full stop is the turn mark: coral normally, bottle green once a new line from the other person has reached
/// this device's mailbox and nobody has opened the private area since (here, or read on another of my devices).
/// The state comes from the locked-mode mailbox watch, which holds no key that opens anything.
class DeskTurn {
  DeskTurn({required this.load, required this.save});

  /// The newest mailbox key already dealt with (seen while open, or cleared). Push ids sort by time, so anything newer
  /// is new. Persisted so a relaunch with lines still waiting in this Mac's mailbox doesn't light up again.
  final Future<String?> Function() load;
  final Future<void> Function(String mark) save;

  final ValueNotifier<bool> lit = ValueNotifier(false);
  String? _mark;
  String? _newest;

  /// The newest mailbox key already dealt with (for the Android widget's background check).
  String? get mark => _mark;
  bool _open = false;
  bool _loaded = false;

  Future<void> _ready() async {
    if (_loaded) return;
    _loaded = true;
    final m = await load();
    if (m != null && m.isNotEmpty && (_mark == null || m.compareTo(_mark!) > 0)) _mark = m;
  }

  static String? _max(String? a, String? b) => a == null ? b : (b == null ? a : (a.compareTo(b) >= 0 ? a : b));

  /// Flagged bundles from the other person's devices, by mailbox key, as the watch first sees them.
  Future<void> fresh(Iterable<String> keys) async {
    await _ready();
    if (keys.isEmpty) return;
    final top = keys.reduce((a, b) => a.compareTo(b) >= 0 ? a : b);
    _newest = _max(_newest, top);
    if (_open) {
      await _advance();
      return;
    }
    final m = _mark;
    if (m == null || top.compareTo(m) > 0) lit.value = true;
  }

  /// Opened here, or read on another of my devices: back to coral.
  Future<void> clear() async {
    await _ready();
    lit.value = false;
    await _advance();
  }

  Future<void> _advance() async {
    final n = _max(_mark, _newest);
    if (n != null && n != _mark) {
      _mark = n;
      await save(n);
    }
  }

  /// While the private area is open on this Mac nothing lights; opening it clears.
  bool get privateOpen => _open;
  set privateOpen(bool v) {
    _open = v;
    if (v) unawaited(clear());
  }
}

/// What the card draws. Built here so it can be tested; the Mac draws it natively (DeskCard.swift).
class DeskFace {
  const DeskFace({required this.on, required this.label, required this.figure, required this.unit, required this.done, required this.goal,
      required this.streak, required this.turn});
  final bool on;
  final String label, figure, unit;
  final int done, goal, streak;
  final bool turn;

  /// The default exam: JEE Main 2028 Session 1, late January 2028 (Kira's target; NTA hasn't dated it yet, so this is
  /// an estimate). Changeable in Settings.
  static final defaultExam = DateTime(2028, 1, 20);

  /// Whole calendar months from today to the exam day.
  static int monthsTo(DateTime exam, DateTime now) => (exam.year - now.year) * 12 + exam.month - now.month - (exam.day < now.day ? 1 : 0);

  static String labelFor(DateTime exam) {
    final s = exam.month <= 2 ? ' · SESSION 1' : (exam.month <= 5 ? ' · SESSION 2' : '');
    return 'JEE MAIN ${exam.year}$s';
  }

  /// Whole calendar days from today to the exam day (local dates, so it ticks over at midnight, not 24 h later).
  static int daysTo(DateTime exam, DateTime now) =>
      DateTime.utc(exam.year, exam.month, exam.day).difference(DateTime.utc(now.year, now.month, now.day)).inDays;

  static DeskFace build({required bool on, required DateTime exam, required DateTime now, required ProgressSnapshot p, required bool turn}) {
    // Far off, a count anyone reads at a glance: months, then weeks, then days, always "to go".
    final d = daysTo(exam, now);
    final m = monthsTo(exam, now);
    final (figure, unit) = switch (d) {
      > 70 when m > 1 => ('$m', ' months to go'),
      > 21 => ('${d ~/ 7}', ' weeks to go'),
      > 1 => ('$d', ' days to go'),
      1 => ('1', ' day to go'),
      0 => ('Exam day', ''),
      _ => ('All the best', ''),
    };
    return DeskFace(on: on, label: labelFor(exam), figure: figure, unit: unit, done: p.solvedToday, goal: p.dailyGoal, streak: p.streak, turn: turn);
  }

  Map<String, Object> toMap() =>
      {'on': on, 'label': label, 'figure': figure, 'unit': unit, 'done': done, 'goal': goal, 'streak': streak, 'turn': turn};

  @override
  bool operator ==(Object other) => other is DeskFace && mapEquals(other.toMap(), toMap());
  @override
  int get hashCode => Object.hashAll(toMap().values);
}

/// Settings > Desk card changed: redraw now instead of at the next minute.
final ValueNotifier<int> deskCardPoke = ValueNotifier(0);

/// Keys in Practice settings.
class DeskSettings {
  static const on = 'deskCard'; // 'off' turns it off; on by default on the Mac
  static const exam = 'examDate'; // yyyy-mm-dd
  static const mark = 'deskMark';

  static DateTime examFrom(String? v) {
    final p = DateTime.tryParse(v ?? '');
    return p == null ? DeskFace.defaultExam : DateTime(p.year, p.month, p.day);
  }

  static String examText(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

/// Keeps the native card in step: on every turn change, Settings change, and once a minute (for the date and the
/// day's questions). Sends only when something changed.
class DeskCard {
  DeskCard({required this.turn, required this.face, MethodChannel? channel, this.onOpen, this.onQuit, this.payload})
      : _ch = channel ?? const MethodChannel('in.rankwise/desk');

  final DeskTurn turn;
  final Future<DeskFace> Function(bool turn) face;
  final VoidCallback? onOpen;

  /// What to send for a face (Android: the drawn card as PNGs, and the state the background check needs). Default:
  /// the face's fields, drawn natively (Mac).
  final Future<Map<String, Object?>> Function(DeskFace f)? payload;

  /// Quit with the card on closes Rankwise down to just the card: lock the private area first.
  final VoidCallback? onQuit;
  final MethodChannel _ch;
  Timer? _t;
  DeskFace? _sent;

  void start() {
    _ch.setMethodCallHandler((call) async {
      if (call.method == 'open') onOpen?.call();
      if (call.method == 'quit') onQuit?.call();
      return null;
    });
    turn.lit.addListener(_poke);
    deskCardPoke.addListener(_poke);
    _t = Timer.periodic(const Duration(minutes: 1), (_) => _poke());
    _poke();
  }

  void _poke() => unawaited(push());

  Future<void> push() async {
    try {
      final f = await face(turn.lit.value);
      if (f == _sent) return;
      _sent = f;
      await _ch.invokeMethod('show', payload == null ? f.toMap() : await payload!(f));
    } catch (e) {
      debugPrint('desk card: $e');
    }
  }

  void stop() {
    _t?.cancel();
    turn.lit.removeListener(_poke);
    deskCardPoke.removeListener(_poke);
  }
}

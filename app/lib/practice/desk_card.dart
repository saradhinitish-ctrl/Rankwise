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
      required this.streak, required this.turn, this.counts = const [], this.examDay = '', this.days = 0, this.formula = 0});
  final bool on;
  final String label, figure, unit;
  final int done, goal, streak;
  final bool turn;

  /// The same countdown in other units (months, weeks, days), tapped through on the Android card. The first is
  /// [figure]/[unit].
  final List<(String, String)> counts;

  /// The exam day spelled out ("Thu, 20 Jan 2028") and the whole days to it, for the card's second bottom line.
  final String examDay;
  final int days;

  /// Today's formula (an index into [DeskFormulas.all]), for the card's third bottom line.
  final int formula;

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
    final counts = <(String, String)>[(figure, unit)];
    void also((String, String) c) {
      if (!counts.contains(c)) counts.add(c);
    }

    if (d > 70 && m > 1) also(('${d ~/ 7}', ' weeks to go'));
    if (d > 21) also(('$d', ' days to go'));
    final dayOfYear = DateTime.utc(now.year, now.month, now.day).difference(DateTime.utc(now.year)).inDays;
    return DeskFace(
        on: on,
        label: labelFor(exam),
        figure: figure,
        unit: unit,
        done: p.solvedToday,
        goal: p.dailyGoal,
        streak: p.streak,
        turn: turn,
        counts: counts,
        examDay: spell(exam),
        days: d,
        formula: (now.year * 400 + dayOfYear) % DeskFormulas.all.length);
  }

  static const _wd = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const _mo = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  static String spell(DateTime d) => '${_wd[d.weekday - 1]}, ${d.day} ${_mo[d.month - 1]} ${d.year}';

  /// One line for the quiet notice that keeps the live card running: reads like the countdown itself.
  String get line {
    final title = label.split(' ').map((w) => w == 'JEE' || w.length < 2 ? w : w[0] + w.substring(1).toLowerCase()).join(' ');
    return '$title · $figure$unit';
  }

  Map<String, Object> toMap() => {
        'on': on,
        'label': label,
        'figure': figure,
        'unit': unit,
        'done': done,
        'goal': goal,
        'streak': streak,
        'turn': turn,
        'counts': [for (final (f, u) in counts) '$f|$u'].join('\n'),
        'examDay': examDay,
        'days': days,
        'formula': formula,
        'formulaText': DeskFormulas.all[formula % DeskFormulas.all.length].$1,
        'formulaSubject': DeskFormulas.all[formula % DeskFormulas.all.length].$2,
      };

  @override
  bool operator ==(Object other) => other is DeskFace && mapEquals(other.toMap(), toMap());
  @override
  int get hashCode => Object.hashAll(toMap().values);
}

/// A formula a day for the card's third bottom line: the kind every JEE aspirant keeps on a sticky note.
class DeskFormulas {
  static const all = <(String, String)>[
    ('v² = u² + 2as', 'Physics'),
    ('s = ut + ½at²', 'Physics'),
    ('F = ma', 'Physics'),
    ('PV = nRT', 'Chemistry'),
    ('E = hν', 'Chemistry'),
    ('λ = h / mv', 'Chemistry'),
    ('sin²θ + cos²θ = 1', 'Maths'),
    ('a² − b² = (a − b)(a + b)', 'Maths'),
    ('T = 2π√(l / g)', 'Physics'),
    ('pH = −log[H⁺]', 'Chemistry'),
    ('V = IR', 'Physics'),
    ('KE = ½mv²', 'Physics'),
    ('ΔG = ΔH − TΔS', 'Chemistry'),
    ('nCr = n! / r!(n − r)!', 'Maths'),
    ('τ = r × F', 'Physics'),
    ('e^(iπ) + 1 = 0', 'Maths'),
    ('P = VI', 'Physics'),
    ('k = A·e^(−Ea/RT)', 'Chemistry'),
    ('d/dx (xⁿ) = nxⁿ⁻¹', 'Maths'),
    ('g = GM / R²', 'Physics'),
    ('1/f = 1/v − 1/u', 'Physics'),
    ('ΔTf = Kf·m', 'Chemistry'),
    ('tan 2θ = 2tanθ / (1 − tan²θ)', 'Maths'),
    ('E = mc²', 'Physics'),
    ('Ecell = E° − (0.059/n) log Q', 'Chemistry'),
    ('∫ eˣ dx = eˣ + C', 'Maths'),
    ('n₁ sin i = n₂ sin r', 'Physics'),
    ('t½ = 0.693 / k', 'Chemistry'),
    ('cos(A + B) = cosA cosB − sinA sinB', 'Maths'),
    ('W = qV', 'Physics'),
  ];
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

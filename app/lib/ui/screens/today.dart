import '../../margin/together.dart' show Mood;
import '../../practice/forecast.dart';
import '../margin/together_view.dart' show weatherIcon;
import 'package:flutter/widgets.dart';

import '../../design/tokens.g.dart';
import '../../practice/content.dart';
import '../../practice/progress.dart';
import '../theme.dart';
import '../widgets/book.dart';
import '../widgets/card.dart';
import '../widgets/keycap.dart';
import '../widgets/marks.dart';
import '../widgets/today_entry.dart';
import '../widgets/date_knock.dart';

const _months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
const _weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const _words = ['zero', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine', 'ten', 'eleven', 'twelve',
  'thirteen', 'fourteen', 'fifteen', 'sixteen', 'seventeen', 'eighteen', 'nineteen', 'twenty'];

String longDate(DateTime d) => '${_weekdays[d.weekday - 1]}, ${d.day} ${_months[d.month - 1]}';

/// A number as a printed book would set it in running text: words up to twenty, figures after.
String spelled(int n) => n >= 0 && n < _words.length ? _words[n] : '$n';

String _ordinalWord(int n) => switch (n) {
      1 => 'first', 2 => 'second', 3 => 'third', 4 => 'fourth', 5 => 'fifth', 6 => 'sixth', 7 => 'seventh',
      8 => 'eighth', 9 => 'ninth', 10 => 'tenth', 11 => 'eleventh', 12 => 'twelfth', _ => '${n}th',
    };

int _dayOfYear(DateTime d) => d.difference(DateTime(d.year)).inDays + 1;

String subjectTag(String id) => switch (id) { 'physics' => 'phys', 'chemistry' => 'chem', _ => 'maths' };

/// A small-caps label in Fell, lower-cased so every letter sets as a small cap.
class BookLabel extends StatelessWidget {
  const BookLabel(this.text, {super.key, this.color, this.size});
  final String text;
  final Color? color;
  final double? size;
  @override
  Widget build(BuildContext context) =>
      Text(text.toLowerCase(), style: context.type.label.copyWith(color: color, fontSize: size));
}

/// Today (6.2, 6.5), set as the first page of the practice book: the date and streak, the morning's paper, the daily
/// goal as answer-sheet bubbles, the diagnostic or the weak spot, revision, and the week in figures.
class TodayScreen extends StatelessWidget {
  const TodayScreen({super.key, required this.content, required this.progress, required this.now, this.onStartSet,
      this.onStartDiagnostic, this.onContinue, this.onRevise, this.onWeakSpot, this.onTitleHold});
  final Content content;
  final ProgressSnapshot progress;
  final DateTime now;
  final VoidCallback? onStartSet, onStartDiagnostic, onContinue, onRevise, onWeakSpot, onTitleHold;

  @override
  Widget build(BuildContext context) {
    final set = content.dailySet(now);
    return LayoutBuilder(builder: (context, box) {
      final wide = box.maxWidth >= 760;
      final padX = wide ? 56.0 : 24.0;
      final left = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _DailyPaper(set: set, content: content, onStart: onStartSet, wide: wide),
      ]);
      final right = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _Goal(progress: progress, wide: wide),
        const SizedBox(height: 32),
        if (progress.solvedTotal == 0)
          _Diagnostic(count: content.diagnostic().length, onStart: onStartDiagnostic)
        else if (progress.lastUnitId != null)
          _Continue(unit: content.unitById[progress.lastUnitId]!, left: progress.leftInLastUnit, onStart: onContinue)
        else if (progress.weakUnitId != null)
          _WeakSpot(unit: content.unitById[progress.weakUnitId]!, right: progress.weakRight, tried: progress.weakTried, onStart: onWeakSpot),
        const SizedBox(height: 24),
        _Revision(due: progress.revisionDue, onRevise: onRevise),
      ]);
      return SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(padX + (wide ? 16 : 0), wide ? 36 : 32, padX, 48),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1040),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _Head(now: now, streak: progress.streak, wide: wide, onTitleHold: onTitleHold),
              const SizedBox(height: 28),
              if (wide)
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(flex: 5, child: left),
                  const SizedBox(width: 56),
                  Expanded(flex: 4, child: right),
                ])
              else ...[
                _Goal(progress: progress, wide: false),
                const SizedBox(height: 32),
                RwCard(padding: const EdgeInsets.all(20), child: left),
                const SizedBox(height: 32),
                if (progress.solvedTotal == 0) ...[
                  _Diagnostic(count: content.diagnostic().length, onStart: onStartDiagnostic),
                  const SizedBox(height: 32),
                ] else if (progress.lastUnitId != null) ...[
                  _Continue(unit: content.unitById[progress.lastUnitId]!, left: progress.leftInLastUnit, onStart: onContinue),
                  const SizedBox(height: 32),
                ],
                _Revision(due: progress.revisionDue, onRevise: onRevise),
              ],
              if (progress.weekAnswered.length == 7) ...[
                const SizedBox(height: 40),
                _Week(progress: progress, now: now, wide: wide),
              ],
            ]),
          ),
        ),
      );
    });
  }
}

class _Head extends StatelessWidget {
  const _Head({required this.now, required this.streak, required this.wide, this.onTitleHold});
  final DateTime now;
  final int streak;
  final bool wide;
  final VoidCallback? onTitleHold;
  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    final t = rw.type;
    final streakLine = streak == 0
        ? ' · no streak yet'
        : ' · the ${_ordinalWord(streak)} day of your streak';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            TodayHold(
              key: const ValueKey('today-title'),
              onHold: onTitleHold,
              child: Text.rich(TextSpan(children: [
                const TextSpan(text: 'Today'),
                TextSpan(text: '.', style: TextStyle(color: rw.p.coralText)),
              ]), style: t.figure(wide ? 68 : 48)),
            ),
            SizedBox(height: wide ? 6 : 12),
            Wrap(spacing: wide ? 0 : 12, runSpacing: 4, children: [
              DateKnock(key: const ValueKey('today-date'), child: Text(longDate(now), style: t.aside.copyWith(fontSize: 17))),
              ValueListenableBuilder<int?>(
                valueListenable: studyForecast,
                builder: (context, i, _) => i == null || i < 0 || i >= Mood.values.length
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsets.only(left: 8, top: 2),
                        child: Semantics(label: 'Forecast', child: Icon(weatherIcon(i), key: const ValueKey('forecast'), size: 18, color: rw.p.coralText)),
                      ),
              ),
              if (wide)
                Text(streakLine, style: t.aside.copyWith(fontSize: 17))
              else if (streak > 0)
                Text('$streak-day streak', style: t.aside.copyWith(fontSize: 15, color: rw.p.coralText)),
            ]),
          ]),
        ),
        if (wide)
          Padding(
            padding: const EdgeInsets.only(bottom: 10, right: 8),
            child: InkStamp(big: '${now.day} ${_months[now.month - 1].substring(0, 3).toUpperCase()}', small: 'SET Nº ${_dayOfYear(now)}'),
          ),
      ]),
      SizedBox(height: wide ? 14 : 20),
      const DoubleRule(),
    ]);
  }
}

String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

class _DailyPaper extends StatelessWidget {
  const _DailyPaper({required this.set, required this.content, this.onStart, this.wide = true});
  final bool wide;
  final List<Question> set;
  final Content content;
  final VoidCallback? onStart;
  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    final t = rw.type;
    final shown = set.take(wide ? 6 : 3).toList();
    final easy = [for (var i = 0; i < set.length; i++) if (set[i].difficulty == 1) roman(i + 1)];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (wide) ...[
        BookLabel('Daily paper · ${spelled(set.length)} questions'),
        const SizedBox(height: 6),
      ],
      Text('Daily practice set', style: t.title1),
      const SizedBox(height: 2),
      Text(wide ? 'A short mixed paper across all three subjects, set fresh every morning.' : '${_cap(spelled(set.length))} questions across all three subjects, fresh every morning.',
          style: t.aside.copyWith(fontSize: 14.5)),
      const SizedBox(height: 10),
      for (var i = 0; i < shown.length; i++)
        _PaperRow(index: i + 1, q: shown[i], unit: content.unitById[shown[i].unit]!, wide: wide),
      if (shown.length < set.length)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(children: [
            SizedBox(width: 40, child: Text('${roman(shown.length + 1)}.', style: t.aside.copyWith(fontSize: 15, color: rw.p.inkFaint))),
            Text('… and ${spelled(set.length - shown.length)} more', style: t.body.copyWith(color: rw.p.inkFaint)),
          ]),
        ),
      const SizedBox(height: 20),
      Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 20, runSpacing: 8, children: [
        Keycap(label: 'Start set', size: Keycaps.l, onPressed: onStart ?? () {}),
        if (wide && easy.isNotEmpty)
          Transform.rotate(
            angle: -0.035,
            child: Text.rich(TextSpan(children: [
              TextSpan(text: '← ', style: t.body.copyWith(fontSize: 18, color: rw.p.inkSoft)),
              TextSpan(text: '${easy.take(2).join(' and ')} ${easy.length == 1 ? 'is a quick one' : 'are quick ones'}'),
            ]), style: t.note.copyWith(fontSize: 27, color: rw.pencil.withValues(alpha: 0.75))),
          ),
      ]),
    ]);
  }
}

class _PaperRow extends StatelessWidget {
  const _PaperRow({required this.index, required this.q, required this.unit, required this.wide});
  final int index;
  final Question q;
  final Unit unit;
  final bool wide;
  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    final t = rw.type;
    final hue = rw.p.hue(subjectHue(unit.subjectId));
    return DecoratedBox(
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: rw.p.inkFaint.withValues(alpha: 0.35), width: 0.8))),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            SizedBox(width: wide ? 40 : 28, child: Text('${roman(index)}.', style: t.aside.copyWith(fontSize: 15, color: rw.p.inkFaint))),
            SizedBox(width: wide ? 60 : 48, child: BookLabel(subjectTag(unit.subjectId), color: hue.text)),
          Expanded(child: Text(unit.name, style: t.body, maxLines: 1, overflow: TextOverflow.ellipsis)),
          if (wide) ...[Text(q.isNumerical ? 'numerical' : 'single', style: t.aside.copyWith(color: rw.p.inkFaint)), const SizedBox(width: 14)],
          _Difficulty(level: q.difficulty),
        ]),
      ),
    );
  }
}

class _Difficulty extends StatelessWidget {
  const _Difficulty({required this.level});
  final int level;
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Semantics(
      label: ['Easy', 'Medium', 'Hard'][(level - 1).clamp(0, 2)],
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 1; i <= 3; i++)
          Container(
            width: 9,
            height: 9,
            margin: const EdgeInsets.only(left: 3),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: i <= level ? context.rw.pencil : null,
              border: Border.all(color: i <= level ? context.rw.pencil : p.inkSoft, width: 1),
            ),
          ),
      ]),
    );
  }
}

class _Goal extends StatelessWidget {
  const _Goal({required this.progress, required this.wide});
  final ProgressSnapshot progress;
  final bool wide;
  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    final t = rw.type;
    final goal = progress.dailyGoal;
    final done = progress.solvedToday;
    final need = (5 - done).clamp(0, 5);
    final lit = progress.streak > 0;
    final shown = goal.clamp(1, 40);
    final perRow = 10;
    final bubble = wide ? 26.0 : 24.0;
    if (!wide) {
      // Phone: one line and a slim bar, instead of a grid of numbered circles.
      final frac = goal <= 0 ? 0.0 : (done / goal).clamp(0.0, 1.0);
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          RollingNumber('$done', style: t.figure(56)),
          Padding(
            padding: const EdgeInsets.only(bottom: 6, left: 2),
            child: Text('/$goal', style: t.aside.copyWith(fontSize: 22, color: rw.p.inkFaint)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                need == 0
                    ? 'Today counts. Keep going.'
                    : '$need more ${need == 1 ? 'question' : 'questions'} to ${lit ? 'keep' : 'start'} your streak.',
                style: t.callout.copyWith(fontSize: 14.5, height: 1.35),
              ),
            ),
          ),
        ]),
        const SizedBox(height: 8),
        LayoutBuilder(builder: (context, box) => Stack(children: [
              Container(key: const ValueKey('goal-track'), height: 5, width: box.maxWidth, color: rw.p.inkFaint.withValues(alpha: 0.2)),
              Container(key: const ValueKey('goal-fill'), height: 5, width: box.maxWidth * frac, color: rw.pencil),
            ])),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const BookLabel('Daily goal'),
      const SizedBox(height: 4),
      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        RollingNumber('$done', style: t.figure(wide ? 96 : 80)),
        Padding(
          padding: const EdgeInsets.only(bottom: 10, left: 2),
          child: Text('/$goal', style: t.aside.copyWith(fontSize: 28, color: rw.p.inkFaint)),
        ),
        const SizedBox(width: 18),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              need == 0
                  ? 'Today counts. Keep going.'
                  : 'Solve $need more ${need == 1 ? 'question' : 'questions'} today to ${lit ? 'keep' : 'start'} your streak.',
              style: t.callout.copyWith(fontSize: 14.5, height: 1.45),
            ),
          ),
        ),
      ]),
      const SizedBox(height: 14),
      LayoutBuilder(builder: (context, box) {
        final gap = ((box.maxWidth - perRow * bubble) / (perRow - 1)).clamp(4.0, 14.0);
        return Wrap(spacing: gap, runSpacing: 9, children: [
          for (var i = 0; i < shown; i++) PencilBubble(filled: i < done, label: '${i + 1}', size: bubble, seed: i),
        ]);
      }),
      const SizedBox(height: 10),
      Text('$done of $goal questions', style: t.aside),
    ]);
  }
}

/// A boxed note on the page: a hairline frame with a second line inside, a small-caps head and a link.
class _Boxed extends StatelessWidget {
  const _Boxed({required this.label, required this.children});
  final String label;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => RwCard(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [BookLabel(label), const SizedBox(height: 8), ...children]),
      );
}

class _Diagnostic extends StatelessWidget {
  const _Diagnostic({required this.count, this.onStart});
  final int count;
  final VoidCallback? onStart;
  @override
  Widget build(BuildContext context) {
    final t = context.type;
    return _Boxed(label: 'Start here', children: [
      Text('Find your starting point', style: t.title2),
      const SizedBox(height: 4),
      Text('$count questions, 5 per subject, about 15 minutes. Your study plan is built from the result.', style: t.body),
      const SizedBox(height: 14),
      Keycap(label: 'Start diagnostic', size: Keycaps.m, onPressed: onStart ?? () {}),
    ]);
  }
}

class _Continue extends StatelessWidget {
  const _Continue({required this.unit, required this.left, this.onStart});
  final Unit unit;
  final int left;
  final VoidCallback? onStart;
  @override
  Widget build(BuildContext context) {
    final t = context.type;
    return _Boxed(label: 'Where you left off', children: [
      Text(unit.name, style: t.title2),
      const SizedBox(height: 2),
      Text('${spelled(left)} ${left == 1 ? 'question' : 'questions'} left in this chapter.', style: t.aside.copyWith(fontSize: 14.5)),
      const SizedBox(height: 14),
      Keycap(label: 'Continue', size: Keycaps.m, onPressed: onStart ?? () {}),
    ]);
  }
}

class _WeakSpot extends StatelessWidget {
  const _WeakSpot({required this.unit, required this.right, required this.tried, this.onStart});
  final Unit unit;
  final int right, tried;
  final VoidCallback? onStart;
  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    final t = rw.type;
    return _Boxed(label: 'Weak spot', children: [
      Text.rich(TextSpan(children: [
        TextSpan(text: '${unit.name} — '),
        TextSpan(text: '$right of $tried', style: TextStyle(fontStyle: FontStyle.italic, color: rw.p.coralText)),
        const TextSpan(text: ' right so far.'),
      ]), style: t.body.copyWith(fontSize: 16, height: 1.45)),
      if (onStart != null) ...[
        const SizedBox(height: 12),
        Keycap(label: 'Work on it', size: Keycaps.m, tone: KeycapTone.secondary, onPressed: onStart),
      ],
    ]);
  }
}

class _Revision extends StatelessWidget {
  const _Revision({required this.due, this.onRevise});
  final int due;
  final VoidCallback? onRevise;
  @override
  Widget build(BuildContext context) {
    final t = context.type;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const BookLabel('Revision'),
      const SizedBox(height: 6),
      Text(due == 0 ? 'Nothing to revise yet' : '$due due for revision', style: t.title2),
      const SizedBox(height: 2),
      Text(
        due == 0
            ? 'Questions you get wrong or bookmark come back here on the right day.'
            : 'Spaced repetition picked these for today.',
        style: t.aside.copyWith(fontSize: 14.5),
      ),
      if (due > 0) ...[
        const SizedBox(height: 12),
        Keycap(label: 'Revise', tone: KeycapTone.secondary, onPressed: onRevise ?? () {}),
      ],
    ]);
  }
}

/// The last seven days as a ruled ledger: accuracy in figures, a pencil bar, and how many were done.
class _Week extends StatelessWidget {
  const _Week({required this.progress, required this.now, required this.wide});
  final ProgressSnapshot progress;
  final DateTime now;
  final bool wide;
  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    final t = rw.type;
    const short = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];
    Widget day(int i) {
      final d = now.subtract(Duration(days: 6 - i));
      final n = progress.weekAnswered[i], c = progress.weekCorrect[i];
      final pct = n == 0 ? null : (100 * c / n).round();
      final low = pct != null && pct < 50;
      final today = i == 6;
      final ink = low ? rw.p.coralText : rw.p.ink;
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        BookLabel(today ? 'today' : short[d.weekday - 1], color: today ? rw.p.coralText : rw.p.inkFaint),
        const SizedBox(height: 4),
        Text.rich(TextSpan(children: [
          TextSpan(text: pct == null ? '—' : '$pct'),
          if (pct != null) TextSpan(text: '%', style: t.aside.copyWith(fontSize: 14, color: rw.p.inkFaint)),
        ]), style: t.figure(wide ? 30 : 22).copyWith(color: pct == null ? rw.p.inkFaint : ink)),
        const SizedBox(height: 8),
        LayoutBuilder(builder: (context, box) => Stack(children: [
              Container(height: 4, width: box.maxWidth, color: rw.p.inkFaint.withValues(alpha: 0.2)),
              Container(height: 4, width: box.maxWidth * (pct ?? 0) / 100, color: low ? rw.p.coralText : rw.pencil),
            ])),
        if (wide) ...[
          const SizedBox(height: 6),
          Text(n == 0 ? 'rest' : '$n done', style: t.aside),
        ],
      ]);
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(height: 1.5, color: rw.pencil),
      const SizedBox(height: 12),
      const BookLabel('The week, by the numbers'),
      const SizedBox(height: 12),
      IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var i = 0; i < 7; i++) ...[
            if (i > 0) Container(width: 1, margin: EdgeInsets.symmetric(horizontal: wide ? 14 : 6), color: rw.p.inkFaint.withValues(alpha: 0.3)),
            Expanded(child: day(i)),
          ],
        ]),
      ),
    ]);
  }
}

import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';

import '../../design/tokens.g.dart';
import '../../practice/content.dart';
import '../../practice/progress.dart';
import '../theme.dart';
import '../widgets/card.dart';
import '../widgets/illustrations.dart';
import '../widgets/keycap.dart';
import '../widgets/marks.dart';
import '../widgets/sticker.dart';
import '../widgets/subject_chip.dart';

const _months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
const _weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

String longDate(DateTime d) => '${_weekdays[d.weekday - 1]}, ${d.day} ${_months[d.month - 1]}';

/// Today (6.2, 6.5): streak, daily goal ring, continue or the diagnostic invitation, the daily set, revision due.
class TodayScreen extends StatelessWidget {
  const TodayScreen({super.key, required this.content, required this.progress, required this.now, this.onStartSet,
      this.onStartDiagnostic, this.onContinue, this.onRevise});
  final Content content;
  final ProgressSnapshot progress;
  final DateTime now;
  final VoidCallback? onStartSet, onStartDiagnostic, onContinue, onRevise;

  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    final t = rw.type;
    final set = content.dailySet(now);
    return LayoutBuilder(builder: (context, box) {
      final wide = box.maxWidth >= 760;
      final pad = wide ? 40.0 : 16.0;
      final statsRow = wide
          ? IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: _StreakCard(progress: progress)),
              const SizedBox(width: 16),
              Expanded(child: _GoalCard(progress: progress)),
            ]))
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _StreakCard(progress: progress),
              const SizedBox(height: 12),
              _GoalCard(progress: progress),
            ]);
      return SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(pad, wide ? 32 : 16, pad, 40),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Today', style: t.title1),
              const SizedBox(height: 4),
              Highlight(active: true, instant: true, hue: Hue.marigold, child: Text(longDate(now), style: t.callout)),
              const SizedBox(height: 24),
              statsRow,
              const SizedBox(height: 24),
              if (progress.solvedTotal == 0)
                _DiagnosticCard(count: content.diagnostic().length, onStart: onStartDiagnostic, wide: wide)
              else if (progress.lastUnitId != null)
                _ContinueCard(unit: content.unitById[progress.lastUnitId]!, left: progress.leftInLastUnit, onStart: onContinue),
              const SizedBox(height: 24),
              _DailySetCard(set: set, content: content, onStart: onStartSet, wide: wide),
              const SizedBox(height: 24),
              _RevisionCard(due: progress.revisionDue, wide: wide, onRevise: onRevise),
            ]),
          ),
        ),
      );
    });
  }
}

class _StreakCard extends StatelessWidget {
  const _StreakCard({required this.progress});
  final ProgressSnapshot progress;
  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final lit = progress.streak > 0;
    final need = (5 - progress.solvedToday).clamp(0, 5);
    return RwCard(
      child: Row(children: [
        Sticker(id: 'streak-flame', circle: true, padding: const EdgeInsets.all(10), fill: context.pal.marigold50, child: FlameArt(size: 30, lit: lit)),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
              RollingNumber('${progress.streak}', style: t.display),
              const SizedBox(width: 8),
              Text(progress.streak == 1 ? 'day streak' : 'day streak', style: t.bodyEmph),
            ]),
            const SizedBox(height: 4),
            Text(
              need == 0 ? 'Today counts. Keep going.' : 'Solve $need more ${need == 1 ? 'question' : 'questions'} today to ${lit ? 'keep' : 'start'} your streak.',
              style: t.callout,
            ),
          ]),
        ),
      ]),
    );
  }
}

class _GoalCard extends StatelessWidget {
  const _GoalCard({required this.progress});
  final ProgressSnapshot progress;
  @override
  Widget build(BuildContext context) {
    final t = context.type;
    return RwCard(
      child: Row(children: [
        GoalRing(
          done: progress.solvedToday,
          goal: progress.dailyGoal,
          size: 72,
          child: RollingNumber('${progress.solvedToday}', style: t.title2),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${progress.solvedToday} of ${progress.dailyGoal} questions', style: t.title2),
            const SizedBox(height: 4),
            Text('Your daily goal. Change it in Settings.', style: t.callout),
          ]),
        ),
      ]),
    );
  }
}

class _DiagnosticCard extends StatelessWidget {
  const _DiagnosticCard({required this.count, this.onStart, this.wide = true});
  final int count;
  final bool wide;
  final VoidCallback? onStart;
  @override
  Widget build(BuildContext context) {
    final t = context.type;
    return Stack(clipBehavior: Clip.none, children: [
      RwCard(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
        child: () {
          final text = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text('Find your starting point', style: t.title2),
            const SizedBox(height: 4),
            Text('$count questions, 5 per subject, about 15 minutes. Your study plan is built from the result.', style: t.body),
            const SizedBox(height: 16),
            Keycap(label: 'Start diagnostic', icon: Icons.play_arrow_rounded, size: Keycaps.l, onPressed: onStart ?? () {}),
          ]);
          return wide
              ? Row(children: [const CometArt(size: 104), const SizedBox(width: 24), Expanded(child: text)])
              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const CometArt(size: 72), const SizedBox(height: 12), text]);
        }(),
      ),
      const Positioned(top: -12, left: 40, child: Tape()),
    ]);
  }
}

class _ContinueCard extends StatelessWidget {
  const _ContinueCard({required this.unit, required this.left, this.onStart});
  final Unit unit;
  final int left;
  final VoidCallback? onStart;
  @override
  Widget build(BuildContext context) {
    final t = context.type;
    return Stack(clipBehavior: Clip.none, children: [
      RwCard(
        padding: const EdgeInsets.all(24),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Continue', style: t.caption),
              const SizedBox(height: 4),
              Text('${unit.name} · $left left', style: t.title2),
            ]),
          ),
          Keycap(label: 'Continue', size: Keycaps.l, onPressed: onStart ?? () {}),
        ]),
      ),
      const Positioned(top: -12, left: 40, child: Tape()),
    ]);
  }
}

class _DailySetCard extends StatelessWidget {
  const _DailySetCard({required this.set, required this.content, this.onStart, this.wide = true});
  final bool wide;
  final List<Question> set;
  final Content content;
  final VoidCallback? onStart;
  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    final t = rw.type;
    return RwCard(
      padding: EdgeInsets.fromLTRB(wide ? 24 : 16, 20, wide ? 24 : 16, 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Daily practice set', style: t.title2),
              const SizedBox(height: 2),
              Text('${set.length} questions across all three subjects. New set every day.', style: t.callout),
            ]),
          ),
          Keycap(label: 'Start set', size: Keycaps.m, onPressed: onStart ?? () {}),
        ]),
        const SizedBox(height: 16),
        for (var i = 0; i < set.length; i++) ...[
          if (i > 0) Container(height: 1, color: rw.p.rule),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(children: [
              SizedBox(width: 24, child: Text('${i + 1}', style: t.caption)),
              SubjectChip(
                subjectId: content.unitById[set[i].unit]!.subjectId,
                label: _subjectShort(content.unitById[set[i].unit]!.subjectId),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(content.unitById[set[i].unit]!.name, style: t.body, maxLines: 1, overflow: TextOverflow.ellipsis)),
              if (wide) ...[Text(set[i].isNumerical ? 'Numerical' : 'Single correct', style: t.caption), const SizedBox(width: 12)],
              _Difficulty(level: set[i].difficulty),
            ]),
          ),
        ],
      ]),
    );
  }
}

String _subjectShort(String id) => switch (id) { 'physics' => 'Physics', 'chemistry' => 'Chemistry', _ => 'Maths' };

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
            width: 6,
            height: 12,
            margin: const EdgeInsets.only(left: 2),
            decoration: BoxDecoration(color: i <= level ? p.inkSoft : p.rule, borderRadius: BorderRadius.circular(2)),
          ),
      ]),
    );
  }
}

class _RevisionCard extends StatelessWidget {
  const _RevisionCard({required this.due, this.wide = true, this.onRevise});
  final int due;
  final bool wide;
  final VoidCallback? onRevise;
  @override
  Widget build(BuildContext context) {
    final t = context.type;
    return RwCard(
      padding: const EdgeInsets.all(24),
      child: Row(children: [
        Sticker(id: 'revision', fill: context.pal.mint100, padding: const EdgeInsets.all(8),
            child: Icon(Icons.event_repeat_rounded, size: 22, color: const Color(0xFF1B2240))),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(due == 0 ? 'Nothing to revise yet' : '$due due for revision', style: t.title2),
            const SizedBox(height: 2),
            Text(
              due == 0
                  ? 'Questions you get wrong or bookmark come back here on the right day.'
                  : 'Spaced repetition picked these for today.',
              style: t.callout,
            ),
          ]),
        ),
        if (due > 0)
          Keycap(label: 'Revise', tone: KeycapTone.mint, onPressed: onRevise ?? () {})
        else if (wide)
          Text('one step at a time', style: t.note.copyWith(color: context.pal.inkSoft)),
      ]),
    );
  }
}

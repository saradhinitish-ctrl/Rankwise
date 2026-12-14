import 'dart:async';

import 'package:material_ui/material_ui.dart' show Icons, TextField, InputDecoration, InputBorder, TextInputType, Material, MaterialType;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../design/tokens.g.dart';
import '../../practice/db.dart';
import '../../practice/mock.dart';
import '../../practice/repo.dart';
import '../theme.dart';
import '../widgets/book.dart';
import '../widgets/card.dart';
import '../widgets/keycap.dart';
import '../widgets/paper.dart';
import '../widgets/math_text.dart';
import 'question.dart' show OptionTile;

String _pattern(MockPaper p) => p.pattern == Pattern.jeeMain
    ? '${p.questions.length} questions · 3 hours · +4/−1 on MCQs, no negative on numericals'
    : '${p.questions.length} questions · 3 hours · +3/−1';

String _clock(Duration d) {
  final h = d.inHours, m = d.inMinutes % 60, s = d.inSeconds % 60;
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(h)}:${two(m)}:${two(s)}';
}

/// Tests (6.2): the four full mocks and past results.
class TestsScreen extends StatefulWidget {
  const TestsScreen({super.key, required this.library, this.repo, required this.onStart, this.onOpenResult});
  final MockLibrary library;
  final PracticeRepo? repo;
  final ValueChanged<MockPaper> onStart;
  final void Function(MockPaper paper, MockRecord record)? onOpenResult;
  @override
  State<TestsScreen> createState() => _TestsScreenState();
}

class _TestsScreenState extends State<TestsScreen> {
  List<MockRecord> history = const [];

  @override
  void initState() {
    super.initState();
    widget.repo?.mockHistory().then((h) {
      if (mounted) setState(() => history = h);
    });
  }

  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    final t = rw.type;
    final phone = MediaQuery.sizeOf(context).width < 600;
    return ListView(padding: pagePadding(context), children: [
      const PageHead('Tests', standfirst: 'Full mocks in the real pattern, timed and marked like the exam.'),
      for (final p in widget.library.papers) ...[
        RwCard(
          child: () {
            final info = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.title, style: t.title2),
              const SizedBox(height: 4),
              Text(_pattern(p), style: t.callout),
              if (history.any((h) => h.mockId == p.id)) ...[
                const SizedBox(height: 8),
                Text('Best: ${history.where((h) => h.mockId == p.id).map((h) => h.score).reduce((a, b) => a > b ? a : b)} / ${p.maxScore}',
                    style: t.bodyEmph.copyWith(color: rw.p.mintText)),
              ],
            ]);
            final start = Keycap(key: ValueKey('start-${p.id}'), label: 'Start mock', size: phone ? Keycaps.m : Keycaps.l, expand: phone, onPressed: () => widget.onStart(p));
            // Phone: the button sits under the text, full width. Desk: beside it, at the right.
            return phone
                ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [info, const SizedBox(height: 14), start])
                : Row(children: [Expanded(child: info), const SizedBox(width: 16), start]);
          }(),
        ),
        const SizedBox(height: 16),
      ],
      if (history.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text('Past results', style: t.title2),
        const SizedBox(height: 12),
        for (final h in history)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: GestureDetector(
              onTap: () {
                final p = widget.library.byId(h.mockId);
                if (p != null) widget.onOpenResult?.call(p, h);
              },
              child: Row(children: [
                Expanded(child: Text(widget.library.byId(h.mockId)?.title ?? h.mockId, style: t.body)),
                Text('${h.score} / ${h.maxScore}', style: t.bodyEmph),
              ]),
            ),
          ),
      ],
    ]);
  }
}

/// NTA status colours for the question palette.
({Color fill, Color text, Color? dot}) statusColours(PaletteTokens p, QStatus s) => switch (s) {
      QStatus.notVisited => (fill: p.paperSunken, text: p.ink, dot: null),
      QStatus.notAnswered => (fill: p.coral500, text: const Color(0xFFFFFFFF), dot: null),
      QStatus.answered => (fill: p.mint500, text: const Color(0xFFFFFFFF), dot: null),
      QStatus.marked => (fill: p.grape500, text: const Color(0xFFFFFFFF), dot: null),
      QStatus.answeredMarked => (fill: p.grape500, text: const Color(0xFFFFFFFF), dot: p.mint500),
    };

const statusLabels = {
  QStatus.notVisited: 'Not visited',
  QStatus.notAnswered: 'Not answered',
  QStatus.answered: 'Answered',
  QStatus.marked: 'Marked for review',
  QStatus.answeredMarked: 'Answered & marked',
};

/// The CBT layout (6.2): question on the left, palette on the right, 3-hour timer, section tabs.
class CbtScreen extends StatefulWidget {
  const CbtScreen({super.key, required this.paper, required this.onSubmit, this.clock});
  final MockPaper paper;
  final void Function(MockAttempt attempt, DateTime started) onSubmit;
  final DateTime Function()? clock;
  @override
  State<CbtScreen> createState() => CbtScreenState();
}

class CbtScreenState extends State<CbtScreen> {
  late final MockAttempt attempt = MockAttempt(widget.paper);
  late final DateTime started = _now();
  late DateTime shownAt = started;
  int index = 0;
  bool confirming = false;
  Timer? _tick;
  final _field = TextEditingController();
  String? _draft;

  DateTime _now() => (widget.clock ?? DateTime.now)();
  Duration get left => Duration(minutes: widget.paper.minutes) - _now().difference(started);

  @override
  void initState() {
    super.initState();
    attempt.visited[0] = true;
    _load();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (left <= Duration.zero) {
        submit();
      } else {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _field.dispose();
    super.dispose();
  }

  void _load() {
    _draft = attempt.answers[index];
    _field.text = widget.paper.questions[index].isNumerical ? (_draft ?? '') : '';
  }

  void _account() {
    final n = _now();
    attempt.timeMs[index] += n.difference(shownAt).inMilliseconds;
    shownAt = n;
  }

  void go(int i) {
    _account();
    setState(() {
      index = i.clamp(0, widget.paper.questions.length - 1);
      attempt.visited[index] = true;
      _load();
    });
  }

  /// Save & Next: stores the current choice (an empty one leaves the question not answered).
  void saveNext({bool mark = false}) {
    setState(() {
      attempt.answers[index] = (_draft == null || _draft!.trim().isEmpty) ? null : _draft;
      attempt.marked[index] = mark;
    });
    if (index < widget.paper.questions.length - 1) go(index + 1);
  }

  void clear() => setState(() {
        _draft = null;
        _field.clear();
        attempt.answers[index] = null;
      });

  void choose(int option) => setState(() => _draft = '$option');

  void submit() {
    _tick?.cancel();
    _account();
    widget.onSubmit(attempt, started);
  }

  int _sectionOf(int i) {
    var acc = 0;
    for (var s = 0; s < widget.paper.sections.length; s++) {
      acc += widget.paper.sections[s].questions.length;
      if (i < acc) return s;
    }
    return 0;
  }

  int _sectionStart(int s) => widget.paper.sections.take(s).fold(0, (a, x) => a + x.questions.length);

  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    final p = rw.p;
    final t = rw.type;
    final q = widget.paper.questions[index];
    final sec = _sectionOf(index);
    final remaining = left.isNegative ? Duration.zero : left;
    final frac = remaining.inMilliseconds / Duration(minutes: widget.paper.minutes).inMilliseconds;

    final header = Padding(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text(widget.paper.title, style: t.title2, maxLines: 1, overflow: TextOverflow.ellipsis)),
          Icon(Icons.timer_rounded, size: 18, color: remaining.inMinutes < 5 ? p.coralText : p.inkSoft),
          const SizedBox(width: 6),
          Text(_clock(remaining), key: const ValueKey('mock-timer'), style: t.mono.copyWith(color: remaining.inMinutes < 5 ? p.coralText : p.ink)),
        ]),
        const SizedBox(height: 8),
        // The only linear motion in the product: a bar that represents time (5.7).
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: SizedBox(
            height: 4,
            child: Stack(children: [
              Container(color: p.paperSunken),
              FractionallySizedBox(widthFactor: frac.clamp(0, 1), child: Container(color: context.rw.pencil)),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (var s = 0; s < widget.paper.sections.length; s++)
            Keycap(
              key: ValueKey('section-$s'),
              label: widget.paper.sections[s].name,
              size: Keycaps.s,
              tone: s == sec ? KeycapTone.primary : KeycapTone.secondary,
              onPressed: () => go(_sectionStart(s)),
            ),
        ]),
      ]),
    );

    final question = ListView(padding: const EdgeInsets.fromLTRB(24, 8, 24, 24), children: [
      Text('Question ${index + 1}  ·  ${q.isNumerical ? 'Numerical' : 'Single correct'}', style: t.caption),
      const SizedBox(height: 8),
      MathText(q.stem, style: t.body.copyWith(fontSize: 16, height: 1.5)),
      const SizedBox(height: 16),
      if (!q.isNumerical)
        for (var i = 0; i < q.options!.choices.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: OptionTile(
              key: ValueKey('mock-option-$i'),
              letter: String.fromCharCode(65 + i),
              text: q.options!.choices[i],
              selected: _draft == '$i',
              onTap: () => choose(i),
            ),
          )
      else
        RwCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Material(
            type: MaterialType.transparency,
            child: TextField(
              key: const ValueKey('mock-answer'),
              controller: _field,
              keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.\-−,]'))],
              style: t.title2,
              enableSuggestions: false,
              autocorrect: false,
              enableIMEPersonalizedLearning: false,
              decoration: InputDecoration(border: InputBorder.none, hintText: 'Your answer', hintStyle: t.body.copyWith(color: p.inkSoft)),
              onChanged: (v) => _draft = v,
            ),
          ),
        ),
      const SizedBox(height: 20),
      Wrap(spacing: 8, runSpacing: 8, children: [
        Keycap(key: const ValueKey('save-next'), label: 'Save & Next', size: Keycaps.m, onPressed: saveNext),
        Keycap(key: const ValueKey('mark-next'), label: 'Mark for review & Next', size: Keycaps.m, tone: KeycapTone.grape,
            onPressed: () => saveNext(mark: true)),
        Keycap(key: const ValueKey('clear'), label: 'Clear', size: Keycaps.m, tone: KeycapTone.secondary, onPressed: clear),
        if (index > 0)
          Keycap(key: const ValueKey('prev'), label: 'Back', size: Keycaps.m, tone: KeycapTone.ghost, onPressed: () => go(index - 1)),
      ]),
    ]);

    final palette = _Palette(
      attempt: attempt,
      section: sec,
      start: _sectionStart(sec),
      current: index,
      onTap: go,
      onSubmit: () => setState(() => confirming = true),
    );

    return Stack(children: [
      LayoutBuilder(builder: (context, box) {
        if (box.maxWidth >= 860) {
          return Column(children: [
            header,
            Expanded(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(child: question),
                Container(width: 1, color: p.rule),
                SizedBox(width: 300, child: palette),
              ]),
            ),
          ]);
        }
        return Column(children: [header, Expanded(flex: 3, child: question), Container(height: 1, color: p.rule), Expanded(flex: 2, child: palette)]);
      }),
      if (confirming) _ConfirmSubmit(attempt: attempt, onCancel: () => setState(() => confirming = false), onSubmit: submit),
    ]);
  }
}

class _Palette extends StatelessWidget {
  const _Palette({required this.attempt, required this.section, required this.start, required this.current, required this.onTap, required this.onSubmit});
  final MockAttempt attempt;
  final int section, start, current;
  final ValueChanged<int> onTap;
  final VoidCallback onSubmit;
  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    final p = rw.p;
    final t = rw.type;
    final count = attempt.paper.sections[section].questions.length;
    final tally = <QStatus, int>{for (final s in QStatus.values) s: 0};
    for (var i = 0; i < attempt.paper.questions.length; i++) {
      tally[attempt.status(i)] = tally[attempt.status(i)]! + 1;
    }
    return Paper(
      color: p.paperSunken,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        for (final s in QStatus.values)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(children: [
              _Cell(label: '${tally[s]}', status: s, size: 22),
              const SizedBox(width: 8),
              Text(statusLabels[s]!, style: t.caption.copyWith(color: p.ink)),
            ]),
          ),
        const SizedBox(height: 12),
        Text(attempt.paper.sections[section].name, style: t.bodyEmph),
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (var i = start; i < start + count; i++)
            GestureDetector(
              key: ValueKey('palette-$i'),
              onTap: () => onTap(i),
              child: _Cell(label: '${i + 1}', status: attempt.status(i), size: 34, current: i == current),
            ),
        ]),
        const SizedBox(height: 20),
        Keycap(key: const ValueKey('submit-mock'), label: 'Submit', size: Keycaps.l, tone: KeycapTone.primary, onPressed: onSubmit),
      ]),
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({required this.label, required this.status, required this.size, this.current = false});
  final String label;
  final QStatus status;
  final double size;
  final bool current;
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final c = statusColours(p, status);
    return SizedBox(
      width: size,
      height: size,
      child: Stack(clipBehavior: Clip.none, children: [
        Container(
          alignment: Alignment.center,
          decoration: ShapeDecoration(
            color: c.fill,
            shape: RoundedSuperellipseBorder(
              borderRadius: BorderRadius.circular(size / 4),
              side: BorderSide(color: current ? p.ink : p.rule, width: current ? 2 : 1),
            ),
          ),
          child: Text(label, style: context.type.caption.copyWith(color: c.text, fontWeight: FontWeight.w700)),
        ),
        if (c.dot != null)
          Positioned(right: -2, bottom: -2, child: Container(width: 10, height: 10, decoration: ShapeDecoration(color: c.dot, shape: CircleBorder(side: BorderSide(color: p.card, width: 1.5))))),
      ]),
    );
  }
}

class _ConfirmSubmit extends StatelessWidget {
  const _ConfirmSubmit({required this.attempt, required this.onCancel, required this.onSubmit});
  final MockAttempt attempt;
  final VoidCallback onCancel, onSubmit;
  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    final t = rw.type;
    final answered = [for (var i = 0; i < attempt.paper.questions.length; i++) attempt.answers[i] != null].where((x) => x).length;
    return Container(
      color: const Color(0x66000000),
      alignment: Alignment.center,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: RwCard(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Submit the test?', style: t.title2),
            const SizedBox(height: 8),
            Text('You answered $answered of ${attempt.paper.questions.length}. You can\'t change answers after submitting.', style: t.body),
            const SizedBox(height: 20),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              Keycap(key: const ValueKey('cancel-submit'), label: 'Keep going', size: Keycaps.m, tone: KeycapTone.secondary, onPressed: onCancel),
              const SizedBox(width: 8),
              Keycap(key: const ValueKey('confirm-submit'), label: 'Submit', size: Keycaps.m, onPressed: onSubmit),
            ]),
          ]),
        ),
      ),
    );
  }
}

/// Mock analysis (6.6): score, percentile and rank estimate, accuracy by subject, time per question, attempted vs left.
class MockResultScreen extends StatelessWidget {
  const MockResultScreen({super.key, required this.paper, required this.result, this.onDone});
  final MockPaper paper;
  final MockResult result;
  final VoidCallback? onDone;
  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    final p = rw.p;
    final t = rw.type;
    final jee = paper.pattern == Pattern.jeeMain;
    final pct = jee ? percentileEstimate(result.score) : null;
    final times = result.perQuestion.where((x) => x.answer != null).map((x) => x.timeMs).toList();
    final avg = times.isEmpty ? 0 : times.reduce((a, b) => a + b) ~/ times.length;
    Widget stat(String label, String value, {Key? key}) => Expanded(
          child: RwCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: t.caption),
              const SizedBox(height: 4),
              Text(value, key: key, style: t.title1),
            ]),
          ),
        );
    return ListView(padding: pagePadding(context), children: [
      Text('${paper.title}: result', style: t.title1),
      const SizedBox(height: 4),
      Text(_pattern(paper), style: t.callout),
      const SizedBox(height: 20),
      Row(children: [
        stat('Score', '${result.score} / ${result.maxScore}', key: const ValueKey('mock-score')),
        const SizedBox(width: 12),
        stat('Accuracy', '${(result.accuracy * 100).round()}%'),
      ]),
      const SizedBox(height: 12),
      Row(children: [
        stat('Attempted', '${result.attempted}  ·  ${result.left} left'),
        const SizedBox(width: 12),
        stat('Time per question', '${(avg / 1000).round()} s'),
      ]),
      if (pct != null) ...[
        const SizedBox(height: 12),
        Row(children: [
          stat('Percentile (estimate)', pct.toStringAsFixed(2)),
          const SizedBox(width: 12),
          stat('Rank (estimate)', '${rankEstimate(pct)}'),
        ]),
      ],
      const SizedBox(height: 24),
      Text('By subject', style: t.title2),
      const SizedBox(height: 12),
      for (final s in result.subjects)
        Builder(builder: (context) {
          // Phones: the score line goes under the bar instead of beside it.
          final narrow = MediaQuery.sizeOf(context).width < 600;
          final bar = ClipRRect(
            borderRadius: BorderRadius.circular(1),
            child: SizedBox(
              height: 6,
              child: Stack(children: [
                Container(color: p.paperSunken),
                FractionallySizedBox(widthFactor: (s.score / s.max).clamp(0.0, 1.0), child: Container(color: p.mintText.withValues(alpha: 0.8))),
              ]),
            ),
          );
          final line = Text('${s.score}/${s.max} · ${s.correct} right · ${s.wrong} wrong · ${s.left} left',
              style: t.callout, textAlign: narrow ? TextAlign.start : TextAlign.end);
          return Padding(
            padding: EdgeInsets.only(bottom: narrow ? 14 : 10),
            child: narrow
                ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [SizedBox(width: 110, child: Text(s.name, style: t.bodyEmph)), Expanded(child: bar)]),
                    const SizedBox(height: 4),
                    line,
                  ])
                : Row(children: [
                    SizedBox(width: 120, child: Text(s.name, style: t.bodyEmph)),
                    Expanded(child: bar),
                    const SizedBox(width: 12),
                    SizedBox(width: 280, child: line),
                  ]),
          );
        }),
      const SizedBox(height: 20),
      if (onDone != null) Align(alignment: Alignment.centerLeft, child: Keycap(key: const ValueKey('result-done'), label: 'Done', size: Keycaps.m, onPressed: onDone)),
    ]);
  }
}

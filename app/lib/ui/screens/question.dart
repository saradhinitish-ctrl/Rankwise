import 'dart:async';

import 'package:material_ui/material_ui.dart' show Icons, TextField, InputDecoration, InputBorder, TextInputType, Material, MaterialType;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../design/tokens.g.dart';
import '../../practice/check.dart';
import '../../practice/content.dart';
import '../../practice/repo.dart';
import '../../vault/entry_gate.dart';
import '../theme.dart';
import '../widgets/book.dart';
import '../widgets/card.dart';
import '../widgets/keycap.dart';
import '../widgets/marks.dart';
import '../widgets/math_text.dart';
import '../widgets/subject_chip.dart';

/// Where a question is: being answered, being checked, or showing its result.
enum CheckPhase { answering, checking, correct, wrong }

/// One run through a list of questions (daily set, chapter set, diagnostic, revision).
class QuestionSession extends StatefulWidget {
  const QuestionSession({
    super.key,
    required this.title,
    required this.questions,
    required this.content,
    required this.mode,
    this.repo,
    this.onEntry,
    this.onOpen,
    this.onDone,
    this.floor = checkFloor,
  });

  final String title, mode;
  final List<Question> questions;
  final Content content;
  final PracticeRepo? repo;

  /// The entry gesture's check (7.1). Never called for ordinary answers.
  final Future<EntryOutcome> Function(String typed, {bool reset})? onEntry;

  /// Called after an entry check opened the private area.
  final void Function(EntryOutcome outcome)? onOpen;
  final VoidCallback? onDone;
  final Duration floor;

  @override
  State<QuestionSession> createState() => QuestionSessionState();
}

class QuestionSessionState extends State<QuestionSession> {
  int index = 0;
  int correctCount = 0;
  bool finished = false;

  void _next(bool wasCorrect) {
    if (wasCorrect) correctCount++;
    setState(() {
      if (index + 1 >= widget.questions.length) {
        finished = true;
      } else {
        index++;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    if (widget.questions.isEmpty) {
      return Center(child: Text('No questions here yet.', style: t.body));
    }
    if (finished) {
      return _SessionSummary(
        title: widget.title,
        correct: correctCount,
        total: widget.questions.length,
        onDone: widget.onDone,
      );
    }
    return QuestionView(
      key: ValueKey(widget.questions[index].id),
      question: widget.questions[index],
      content: widget.content,
      position: '${index + 1} of ${widget.questions.length}',
      sessionTitle: widget.title,
      mode: widget.mode,
      repo: widget.repo,
      onEntry: widget.onEntry,
      onOpen: widget.onOpen,
      onNext: _next,
      floor: widget.floor,
    );
  }
}

class _SessionSummary extends StatelessWidget {
  const _SessionSummary({required this.title, required this.correct, required this.total, this.onDone});
  final String title;
  final int correct, total;
  final VoidCallback? onDone;
  @override
  Widget build(BuildContext context) {
    final t = context.type;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: RwCard(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            InkStamp(big: 'MARKED', small: '$correct OF $total', color: context.pal.mintText),
            const SizedBox(height: 20),
            Text('$title done', style: t.figure(32), textAlign: TextAlign.center),
            const SizedBox(height: 8),
            RollingNumber('$correct / $total', style: t.figure(64)),
            const SizedBox(height: 4),
            Text('$correct of $total correct. Wrong ones come back for revision.', style: t.callout, textAlign: TextAlign.center),
            const SizedBox(height: 24),
            Keycap(label: 'Done', size: Keycaps.l, onPressed: onDone ?? () {}),
          ]),
        ),
      ),
    );
  }
}

/// A single question: stem, options or a numerical field, Check, solution, bookmark, timer (6.2).
class QuestionView extends StatefulWidget {
  const QuestionView({
    super.key,
    required this.question,
    required this.content,
    required this.mode,
    this.position,
    this.sessionTitle,
    this.repo,
    this.onEntry,
    this.onOpen,
    this.onNext,
    this.floor = checkFloor,
  });

  final Question question;
  final Content content;
  final String mode;
  final String? position, sessionTitle;
  final PracticeRepo? repo;
  final Future<EntryOutcome> Function(String typed, {bool reset})? onEntry;
  final void Function(EntryOutcome outcome)? onOpen;
  final void Function(bool wasCorrect)? onNext;
  final Duration floor;

  @override
  State<QuestionView> createState() => QuestionViewState();
}

@visibleForTesting
class QuestionViewState extends State<QuestionView> {
  final _field = TextEditingController();
  final _fieldFocus = FocusNode();
  int? choice;
  CheckPhase phase = CheckPhase.answering;
  bool showSolution = false, bookmarked = false;
  late final DateTime _shownAt = DateTime.now();
  Timer? _ticker;
  Duration elapsed = Duration.zero;
  int _shake = 0;

  Question get q => widget.question;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && phase == CheckPhase.answering) setState(() => elapsed = DateTime.now().difference(_shownAt));
    });
    widget.repo?.isBookmarked(q.id).then((b) {
      if (mounted) setState(() => bookmarked = b);
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _field.dispose();
    _fieldFocus.dispose();
    super.dispose();
  }

  bool get _canCheck => phase == CheckPhase.answering && (q.isNumerical ? _field.text.trim().isNotEmpty : choice != null);

  /// Ordinary Check: plain Return or a normal tap. Never a PIN attempt (7.1).
  Future<void> check() async {
    if (!_canCheck) return;
    final started = DateTime.now();
    setState(() => phase = CheckPhase.checking);
    final ok = isCorrect(q, choice: choice, typed: _field.text);
    await paced(Future.value(ok), started: started, floor: widget.floor);
    await _finish(ok, record: true);
  }

  /// The entry gesture: ⌥Return (Mac) or holding Check for 1 s (Android), numerical questions only. The
  /// forgotten-PIN variant (17A.3) is ⌥⇧Return or holding Check for 2 s.
  Future<void> entry({bool reset = false}) async {
    if (!q.isNumerical || widget.onEntry == null || phase != CheckPhase.answering || _field.text.trim().isEmpty) {
      return check();
    }
    final started = DateTime.now();
    final typed = _field.text.trim();
    setState(() => phase = CheckPhase.checking);
    final outcome = await paced(widget.onEntry!(typed, reset: reset), started: started, floor: widget.floor);
    if (!mounted) return;
    if (outcome.opensRoom) {
      // Leave the question exactly as it was, so quick hide can return here mid-question (7.4).
      setState(() => phase = CheckPhase.answering);
      widget.onOpen?.call(outcome);
      return;
    }
    // Wrong PINs look like wrong answers; decoy and wipe PINs look like correct ones (7.1, 7.2). Either way the
    // attempt is recorded like any other answer, so Stats can't tell a gesture from an ordinary Check.
    await _finish(outcome.showsCorrect, record: true);
  }

  Future<void> _finish(bool ok, {required bool record}) async {
    final ms = DateTime.now().difference(_shownAt).inMilliseconds;
    if (record) {
      await widget.repo?.record(q, correct: ok, timeMs: ms, mode: widget.mode,
          answer: q.isNumerical ? _field.text.trim() : '${choice ?? ''}');
    }
    if (!mounted) return;
    setState(() {
      phase = ok ? CheckPhase.correct : CheckPhase.wrong;
      if (!ok) _shake++;
    });
    if (ok) {
      HapticFeedback.lightImpact();
    } else {
      HapticFeedback.heavyImpact();
    }
  }

  Future<void> toggleBookmark() async {
    await widget.repo?.setBookmark(q.id, !bookmarked);
    setState(() => bookmarked = !bookmarked);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    if (e.logicalKey == LogicalKeyboardKey.enter || e.logicalKey == LogicalKeyboardKey.numpadEnter) {
      if (phase == CheckPhase.correct || phase == CheckPhase.wrong) {
        widget.onNext?.call(phase == CheckPhase.correct);
        return KeyEventResult.handled;
      }
      if (HardwareKeyboard.instance.isAltPressed) {
        entry(reset: HardwareKeyboard.instance.isShiftPressed);
      } else {
        check();
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    final t = rw.type;
    final p = rw.p;
    final unit = widget.content.unitById[q.unit]!;
    final subject = unit.subjectId;
    final done = phase == CheckPhase.correct || phase == CheckPhase.wrong;

    final header = Row(children: [
      SubjectChip(subjectId: subject, label: switch (subject) { 'physics' => 'Physics', 'chemistry' => 'Chemistry', _ => 'Maths' }),
      const SizedBox(width: 8),
      Flexible(child: Text(unit.name, style: t.callout, maxLines: 1, overflow: TextOverflow.ellipsis)),
      const Spacer(),
      if (widget.position != null) ...[Text(widget.position!, style: t.caption), const SizedBox(width: 16)],
      Icon(Icons.timer_outlined, size: 15, color: p.inkSoft),
      const SizedBox(width: 4),
      Text(_mmss(elapsed), style: t.caption),
      const SizedBox(width: 12),
      Keycap(
        key: const ValueKey('bookmark'),
        icon: bookmarked ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
        size: Keycaps.s,
        tone: bookmarked ? KeycapTone.marigold : KeycapTone.secondary,
        semanticLabel: bookmarked ? 'Remove bookmark' : 'Bookmark',
        onPressed: toggleBookmark,
      ),
    ]);

    Widget answerArea;
    if (q.isNumerical) {
      answerArea = Row(children: [
        SizedBox(
          width: 220,
          child: Material(
            type: MaterialType.transparency,
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: p.card,
                shape: RoundedSuperellipseBorder(
                  borderRadius: BorderRadius.circular(Radii.sm),
                  side: BorderSide(color: phase == CheckPhase.wrong ? p.coral500 : (phase == CheckPhase.correct ? p.mint500 : p.rule), width: 1.5),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Focus(
                  onKeyEvent: _onKey,
                  child: TextField(
                    key: const ValueKey('answer-field'),
                    controller: _field,
                    focusNode: _fieldFocus,
                    autofocus: true,
                    enabled: !done && phase != CheckPhase.checking,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.\-−,]'))],
                    style: t.title2,
                    cursorColor: rw.pencil,
                    // Nothing typed here is ever suggested, learned or saved by the keyboard (16).
                    enableSuggestions: false,
                    autocorrect: false,
                    enableIMEPersonalizedLearning: false,
                    decoration: InputDecoration(border: InputBorder.none, hintText: 'Your answer', hintStyle: t.body.copyWith(color: p.inkSoft)),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (q.unitLabel.isNotEmpty) ...[const SizedBox(width: 12), Text(q.unitLabel, style: t.bodyEmph.copyWith(color: p.inkSoft))],
      ]);
    } else {
      final opts = q.options!;
      answerArea = Focus(
        autofocus: true,
        onKeyEvent: _onKey,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var i = 0; i < opts.choices.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OptionTile(
                key: ValueKey('option-$i'),
                letter: 'ABCD'[i],
                text: opts.choices[i],
                selected: choice == i,
                state: !done ? null : (i == opts.correct ? true : (choice == i ? false : null)),
                onTap: done || phase == CheckPhase.checking ? null : () => setState(() => choice = i),
              ),
            ),
        ]),
      );
    }

    final feedback = switch (phase) {
      CheckPhase.correct => _Verdict(correct: true, shake: _shake),
      CheckPhase.wrong => _Verdict(
          correct: false,
          shake: _shake,
          detail: q.isNumerical ? 'Answer: ${formatAnswer(q.answer!)}${q.unitLabel.isEmpty ? '' : ' ${q.unitLabel}'}' : 'Answer: ${'ABCD'[q.options!.correct]}',
        ),
      _ => const SizedBox.shrink(),
    };

    // Phones get the whole width: the card's ruled margin and the wide padding are for desks (Kira: phones must not
    // look like a shrunk laptop).
    final narrow = MediaQuery.sizeOf(context).width < 600;
    final buttons = <Widget>[
      if (!done)
        Keycap(
          key: const ValueKey('check'),
          label: 'Check',
          size: Keycaps.l,
          expand: narrow,
          loading: phase == CheckPhase.checking,
          onPressed: _canCheck ? check : null,
          onHold: q.isNumerical && widget.onEntry != null ? entry : null,
          onLongHold: q.isNumerical && widget.onEntry != null ? () => entry(reset: true) : null,
        )
      else ...[
        Keycap(key: const ValueKey('next'), label: 'Next', size: Keycaps.l, expand: narrow, onPressed: () => widget.onNext?.call(phase == CheckPhase.correct)),
        Keycap(
          key: const ValueKey('solution'),
          label: showSolution ? 'Hide solution' : 'Show solution',
          tone: KeycapTone.secondary,
          onPressed: () => setState(() => showSolution = !showSolution),
        ),
      ],
    ];
    return SingleChildScrollView(
      padding: narrow ? const EdgeInsets.fromLTRB(12, 12, 12, 32) : const EdgeInsets.fromLTRB(32, 24, 32, 40),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (widget.sessionTitle != null) ...[Text(widget.sessionTitle!, style: t.title2), const SizedBox(height: 12)],
            RwCard(
              ruled: !narrow,
              padding: narrow ? const EdgeInsets.fromLTRB(16, 14, 16, 20) : const EdgeInsets.fromLTRB(60, 16, 24, 24),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                header,
                const SizedBox(height: 16),
                MathText(q.stem, style: t.body.copyWith(fontSize: 16 * rw.textScale, height: 28 / 16)),
                const SizedBox(height: 20),
                answerArea,
                const SizedBox(height: 16),
                if (narrow) ...[
                  Wrap(spacing: 12, runSpacing: 12, children: buttons),
                  if (phase == CheckPhase.correct || phase == CheckPhase.wrong) ...[const SizedBox(height: 14), feedback],
                ] else
                  Row(children: [
                    for (final (i, b) in buttons.indexed) ...[if (i > 0) const SizedBox(width: 12), b],
                    const SizedBox(width: 16),
                    Expanded(child: feedback),
                  ]),
                if (showSolution) ...[
                  const SizedBox(height: 20),
                  Align(alignment: Alignment.centerLeft, child: Highlight(active: true, instant: true, hue: Hue.mint, child: Text('Solution', style: t.figure(24)))),
                  const SizedBox(height: 8),
                  for (var i = 0; i < q.steps.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        SizedBox(width: 24, child: Text('${i + 1}.', style: t.bodyEmph)),
                        Expanded(child: MathText(q.steps[i], style: t.body)),
                      ]),
                    ),
                ],
              ]),
            ),
            const SizedBox(height: 8),
            Text(q.source == 'original' ? 'Question written for Rankwise' : q.source, style: t.caption),
          ]),
        ),
      ),
    );
  }
}

String _mmss(Duration d) => '${d.inMinutes.toString().padLeft(2, '0')}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

class OptionTile extends StatelessWidget {
  const OptionTile({super.key, required this.letter, required this.text, required this.selected, this.state, this.onTap});
  final String letter, text;
  final bool selected;
  final bool? state; // true: the correct option after checking; false: the chosen wrong option
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    final p = rw.p;
    final t = rw.type;
    // Book inks: a pencilled bubble when chosen, a green or red ink ring once marked.
    final Color ink = rw.pencil;
    final Color border = state == true ? p.mintText : (state == false ? p.coralText : (selected ? ink : p.rule));
    final Color fill = state == true ? p.mint50 : (state == false ? p.coral50 : p.card.withValues(alpha: 0.6));
    final onLight = state != null;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: ShapeDecoration(
            color: fill,
            shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(Radii.sm), side: BorderSide(color: border, width: selected || state != null ? 2 : 1)),
          ),
          child: Row(children: [
            Container(
              width: 26,
              height: 26,
              alignment: Alignment.center,
              decoration: ShapeDecoration(
                color: selected || state != null ? border : null,
                shape: CircleBorder(side: BorderSide(color: selected || state != null ? border : p.inkFaint, width: 1.2)),
              ),
              child: Text(letter, style: t.label.copyWith(fontSize: 14, letterSpacing: 0, color: selected || state != null ? (rw.night && state == null ? p.paper : const Color(0xFFF7F1E4)) : p.ink)),
            ),
            const SizedBox(width: 12),
            // Tinted fills stay light in Night too, so their text keeps Day ink.
            Expanded(child: MathText(text, style: t.body.copyWith(color: onLight ? paletteLight.ink : p.ink))),
          ]),
        ),
      ),
    );
  }
}

class _Verdict extends StatelessWidget {
  const _Verdict({required this.correct, required this.shake, this.detail});
  final bool correct;
  final int shake;
  final String? detail;
  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    final t = rw.type;
    final h = rw.p.hue(correct ? Hue.mint : Hue.coral);
    return TweenAnimationBuilder<double>(
      key: ValueKey('verdict-$correct-$shake'),
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: rw.access.reduceMotion ? 150 : 420),
      builder: (context, v, child) {
        // Wrong: a short horizontal shake; correct: a stamp that lands from 1.3 to 1.
        final dx = correct || rw.access.reduceMotion ? 0.0 : 6 * (1 - v) * (v * 18.85).remainder(6.283).sign;
        final scale = correct && !rw.access.reduceMotion ? 1.3 - 0.3 * Curves.easeOutBack.transform(v) : 1.0;
        return Opacity(opacity: v.clamp(0, 1), child: Transform.translate(offset: Offset(dx, 0), child: Transform.scale(scale: scale, alignment: Alignment.centerLeft, child: child)));
      },
      child: Row(children: [
        // Marked in the margin like a teacher's ink: a ruled box, slightly askew, bitten by the paper.
        Transform.rotate(
          angle: (correct ? -2.5 : 2) * 3.14159 / 180,
          child: Bitten(
            child: Container(
              padding: const EdgeInsets.fromLTRB(10, 3, 12, 4),
              decoration: BoxDecoration(border: Border.all(color: h.text, width: 1.8), borderRadius: BorderRadius.circular(2)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(correct ? Icons.check_rounded : Icons.close_rounded, size: 17, color: h.text),
                const SizedBox(width: 5),
                Text(correct ? 'Correct' : 'Not quite', style: t.figure(20).copyWith(color: h.text, fontStyle: FontStyle.italic)),
              ]),
            ),
          ),
        ),
        if (detail != null) ...[const SizedBox(width: 12), Flexible(child: Text(detail!, style: t.bodyEmph.copyWith(color: h.text)))],
      ]),
    );
  }
}

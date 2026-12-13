import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/practice/check.dart';
import 'package:rankwise/practice/content.dart';
import 'package:rankwise/practice/db.dart';
import 'package:rankwise/practice/mock.dart';
import 'package:rankwise/practice/repo.dart';
import 'package:rankwise/ui/screens/tests.dart';
import 'package:rankwise/ui/theme.dart';

import 'support/ui_harness.dart';

Widget harness(Widget child) => MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: (context, c) => RwScope(night: false, child: c!),
      home: child,
    );

String rightAnswer(Question q) => q.isNumerical ? formatAnswer(q.answer!) : '${q.options!.correct}';
String wrongAnswer(Question q) => q.isNumerical ? formatAnswer(q.answer! * 2 + 5) : '${(q.options!.correct + 1) % q.options!.choices.length}';

/// Marks computed straight from the answer key, independently of MockPaper.marks.
int keyMarks(Pattern p, Question q, String? a) {
  if (a == null) return 0;
  final right = a == rightAnswer(q);
  if (p == Pattern.bitsat) return right ? 3 : -1;
  return right ? 4 : (q.isNumerical ? 0 : -1);
}

void main() {
  final c = loadContent();
  final lib = MockLibrary(c);

  group('assembly', () {
    test('three JEE Main papers: per subject 20 single-correct + 5 numerical, 75 in all, 180 minutes', () {
      final jee = lib.papers.where((p) => p.pattern == Pattern.jeeMain).toList();
      expect(jee, hasLength(3));
      for (final p in jee) {
        expect(p.questions, hasLength(75));
        expect(p.minutes, 180);
        expect(p.maxScore, 300);
        expect(p.questions.map((q) => q.id).toSet(), hasLength(75), reason: 'no repeats inside one paper');
        for (final s in p.sections) {
          expect(s.questions.where((q) => !q.isNumerical), hasLength(20), reason: '${p.id} ${s.name}');
          expect(s.questions.where((q) => q.isNumerical), hasLength(5), reason: '${p.id} ${s.name}');
        }
      }
    });

    test('one BITSAT paper of 130 single-correct questions', () {
      final b = lib.byId('bitsat-1')!;
      expect(b.questions, hasLength(130));
      expect(b.questions.every((q) => !q.isNumerical), isTrue);
      expect(b.questions.map((q) => q.id).toSet(), hasLength(130));
      expect(b.maxScore, 390);
    });

    test('balanced chapter weightage: each section spreads across its units', () {
      for (final p in lib.papers) {
        for (final s in p.sections) {
          final subject = c.subjects.firstWhere((x) => x.name == s.name);
          final unitsWithMcq = subject.units.where((u) => c.questions.any((q) => q.unit == u.id && !q.isNumerical)).length;
          final covered = s.questions.map((q) => q.unit).toSet().length;
          expect(covered, greaterThanOrEqualTo(unitsWithMcq.clamp(0, 20)), reason: '${p.id} ${s.name}');
        }
      }
    });

    test('assembly is deterministic', () {
      final again = MockLibrary(c);
      for (var i = 0; i < lib.papers.length; i++) {
        expect(again.papers[i].questions.map((q) => q.id), lib.papers[i].questions.map((q) => q.id));
      }
    });
  });

  group('marking', () {
    for (final paper in lib.papers) {
      test('${paper.id}: every question scored against the answer key', () {
        final n = paper.questions.length;
        // Pattern: right, wrong, blank, repeated.
        final answers = [
          for (var i = 0; i < n; i++)
            switch (i % 3) { 0 => rightAnswer(paper.questions[i]), 1 => wrongAnswer(paper.questions[i]), _ => null }
        ];
        final r = MockResult.of(paper, answers, List.filled(n, 1000));
        var expected = 0;
        for (var i = 0; i < n; i++) {
          final m = keyMarks(paper.pattern, paper.questions[i], answers[i]);
          expect(r.perQuestion[i].marks, m, reason: paper.questions[i].id);
          expected += m;
        }
        expect(r.score, expected);
        expect(r.left, answers.where((a) => a == null).length);
        expect(r.correct + r.wrong + r.left, n);
        expect(r.subjects.fold<int>(0, (a, s) => a + s.score), r.score);

        final all = MockResult.of(paper, [for (final q in paper.questions) rightAnswer(q)], List.filled(n, 0));
        expect(all.score, paper.maxScore);
        final none = MockResult.of(paper, List.filled(n, null), List.filled(n, 0));
        expect(none.score, 0);
        final wrong = MockResult.of(paper, [for (final q in paper.questions) wrongAnswer(q)], List.filled(n, 0));
        expect(wrong.score, -paper.questions.where((q) => paper.pattern == Pattern.bitsat || !q.isNumerical).length);
      });
    }

    test('JEE Main: no negative marking on numericals', () {
      final p = lib.papers.first;
      final numQ = p.questions.firstWhere((q) => q.isNumerical);
      final mcq = p.questions.firstWhere((q) => !q.isNumerical);
      expect(p.marks(numQ, wrongAnswer(numQ)), 0);
      expect(p.marks(numQ, rightAnswer(numQ)), 4);
      expect(p.marks(mcq, wrongAnswer(mcq)), -1);
      expect(p.marks(mcq, ''), 0);
    });

    test('stored detail round-trips to the same result', () {
      final p = lib.papers[1];
      final answers = [for (var i = 0; i < p.questions.length; i++) i.isEven ? rightAnswer(p.questions[i]) : null];
      final r = MockResult.of(p, answers, List.filled(p.questions.length, 2000));
      final back = MockResult.fromDetail(p, r.toJson());
      expect(back.score, r.score);
      expect(back.correct, r.correct);
    });

    test('percentile estimate rises with score and rank falls', () {
      var last = -1.0;
      for (var s = 0; s <= 300; s += 5) {
        final pct = percentileEstimate(s);
        expect(pct, greaterThanOrEqualTo(last));
        last = pct;
      }
      expect(percentileEstimate(300), 100);
      expect(rankEstimate(99), lessThan(rankEstimate(90)));
    });

    test('repo saves the mock and records answered questions as attempts', () async {
      final db = PracticeDb.memory();
      final repo = PracticeRepo(db, c, clock: () => DateTime(2026, 12, 13, 12));
      final p = lib.papers.first;
      final answers = [for (var i = 0; i < p.questions.length; i++) i < 10 ? rightAnswer(p.questions[i]) : null];
      final r = MockResult.of(p, answers, List.filled(p.questions.length, 1500));
      await repo.saveMock(p, r, started: DateTime(2026, 12, 13, 9));
      final h = await repo.mockHistory();
      expect(h.single.score, 40);
      expect(h.single.maxScore, 300);
      expect((await db.select(db.attempts).get()).where((a) => a.mode == 'mock'), hasLength(10));
      await db.close();
    });
  });

  group('CBT screen', () {
    testWidgets('a full JEE Main mock taken through the UI scores exactly as the answer key says', (tester) async {
      tester.view.physicalSize = const Size(2880, 2000);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final paper = lib.papers.first;
      MockAttempt? submitted;
      var now = DateTime(2026, 12, 13, 9);
      await tester.pumpWidget(harness(CbtScreen(paper: paper, clock: () => now, onSubmit: (a, _) => submitted = a)));
      await tester.pump();

      final n = paper.questions.length;
      final plan = <String?>[];
      for (var i = 0; i < n; i++) {
        final q = paper.questions[i];
        final a = switch (i % 4) { 0 || 1 => rightAnswer(q), 2 => wrongAnswer(q), _ => null };
        plan.add(a);
        if (a != null) {
          if (q.isNumerical) {
            await tester.enterText(find.byKey(const ValueKey('mock-answer')), a);
          } else {
            await tester.tap(find.byKey(ValueKey('mock-option-$a')));
          }
          await tester.pump();
        }
        now = now.add(const Duration(seconds: 30));
        // Every fifth answered question is also marked for review; the mark doesn't change scoring.
        await tester.tap(find.byKey(ValueKey(i % 5 == 0 ? 'mark-next' : 'save-next')));
        await tester.pump();
      }
      expect(find.byKey(const ValueKey('mock-timer')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('submit-mock')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('confirm-submit')));
      await tester.pump();

      expect(submitted, isNotNull);
      final r = submitted!.score();
      var expected = 0;
      for (var i = 0; i < n; i++) {
        expected += keyMarks(paper.pattern, paper.questions[i], plan[i]);
        expect(r.perQuestion[i].answer, plan[i], reason: 'question ${i + 1}');
      }
      expect(r.score, expected);
      expect(submitted!.status(0), QStatus.answeredMarked);
      expect(submitted!.status(3), QStatus.notAnswered);
      expect(submitted!.timeMs.where((t) => t > 0).length, greaterThan(n - 2));

      await tester.pumpWidget(harness(MockResultScreen(paper: paper, result: r)));
      await tester.pump();
      expect(find.text('${r.score} / 300'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('the timer submits automatically at 3 hours', (tester) async {
      tester.view.physicalSize = const Size(2880, 2000);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      var now = DateTime(2026, 12, 13, 9);
      var submitted = false;
      await tester.pumpWidget(harness(CbtScreen(paper: lib.papers.first, clock: () => now, onSubmit: (_, _) => submitted = true)));
      now = now.add(const Duration(minutes: 179, seconds: 59));
      await tester.pump(const Duration(seconds: 1));
      expect(submitted, isFalse);
      expect(find.text('00:00:01'), findsOneWidget);
      now = now.add(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 1));
      expect(submitted, isTrue);
      await tester.pumpWidget(const SizedBox());
    });
  });
}

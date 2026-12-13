import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/practice/analytics.dart';
import 'package:rankwise/practice/check.dart';
import 'package:rankwise/practice/db.dart';
import 'package:rankwise/practice/repo.dart';
import 'package:rankwise/ui/screens/question.dart';
import 'package:rankwise/ui/theme.dart';
import 'package:rankwise/vault/entry_gate.dart';

import 'support/ui_harness.dart';

Widget harness(Widget child) => MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: (context, c) => RwScope(night: false, child: c!),
      home: child,
    );

void main() {
  final c = loadContent();
  final numQ = c.questions.firstWhere((q) => q.isNumerical && q.answer == 80);
  final mcq = c.questions.firstWhere((q) => !q.isNumerical);

  group('analytics', () {
    test('streak: a day counts at 5 answers; today in progress never breaks it; one freeze a week', () {
      const today = 20000;
      expect(streak({}, today), 0);
      expect(streak({today: 4, today - 1: 5, today - 2: 7}, today), 2, reason: 'today (4) still in progress');
      expect(streak({today: 5, today - 1: 5}, today), 2);
      // A missed day bridged by the week's freeze.
      expect(streak({today - 1: 5, today - 3: 5, today - 4: 5}, today), 3);
      // Two missed days in a row break it.
      expect(streak({today - 1: 5, today - 4: 5}, today), 1);
    });

    test('SM-2: wrong resets to tomorrow, correct grows 1, 6, then by ease', () {
      var s = const Sm2().next(correct: false);
      expect(s.interval, 1);
      s = s.next(correct: true);
      expect(s.interval, 1);
      s = s.next(correct: true);
      expect(s.interval, 6);
      s = s.next(correct: true);
      expect(s.interval, greaterThan(6));
    });

    test('proficiency needs 5 attempts and rises with accuracy and speed', () {
      AttemptLite a(bool ok, int ms) => AttemptLite(correct: ok, difficulty: 2, timeMs: ms);
      expect(proficiency([a(true, 1000)]), Proficiency.notStarted);
      expect(proficiency(List.filled(10, a(true, 60000))), Proficiency.examReady);
      expect(proficiency(List.filled(10, a(false, 300000))), Proficiency.beginner);
    });

    test('numerical answers accept 1% or 0.01', () {
      expect(numericMatches('80', 80), isTrue);
      expect(numericMatches('80.5', 80), isTrue);
      expect(numericMatches('81', 80), isFalse);
      expect(numericMatches('0.255', 0.25), isTrue);
      expect(numericMatches('abc', 1), isFalse);
      expect(formatAnswer(80), '80');
      expect(formatAnswer(0.6349), '0.635');
      expect(formatAnswer(1726.47), '1726');
      expect(formatAnswer(12.34), '12.3');
      expect(formatAnswer(6.283), '6.28');
      expect(formatAnswer(0.0042), '0.0042');
      expect(formatAnswer(2.5e-4), '0.00025');
    });
  });

  group('repo', () {
    late PracticeDb db;
    late DateTime clock;
    late PracticeRepo repo;
    setUp(() {
      db = PracticeDb.memory();
      clock = DateTime(2026, 12, 13, 10);
      repo = PracticeRepo(db, c, clock: () => clock);
    });
    tearDown(() => db.close());

    test('fresh database: nothing made up', () async {
      final s = await repo.snapshot();
      expect(s.streak, 0);
      expect(s.solvedTotal, 0);
      expect(s.revisionDue, 0);
      expect(await repo.unitStats(), isEmpty);
    });

    test('attempts drive streak, today count, continue, revision and stats', () async {
      final unit = c.forUnit(numQ.unit);
      for (var d = 2; d >= 1; d--) {
        clock = DateTime(2026, 12, 13 - d, 10);
        for (var i = 0; i < 5; i++) {
          await repo.record(unit[i % unit.length], correct: true, timeMs: 50000, mode: 'practice');
        }
      }
      clock = DateTime(2026, 12, 13, 10);
      await repo.record(mcq, correct: false, timeMs: 90000, mode: 'practice');
      final s = await repo.snapshot();
      expect(s.streak, 2);
      expect(s.solvedToday, 1);
      expect(s.solvedTotal, 11);
      expect(s.lastUnitId, mcq.unit, reason: 'continue where the last practice answer was');
      expect(s.leftInLastUnit, c.forUnit(mcq.unit).length - 1);
      clock = DateTime(2026, 12, 14, 10);
      expect((await repo.dueForRevision()).map((q) => q.id), contains(mcq.id), reason: 'wrong answers come back tomorrow');
      final stats = await repo.unitStats();
      expect(stats[numQ.unit]!.attempted, 10);
      expect(stats[numQ.unit]!.accuracy, 1.0);
    });

    test('bookmarks persist and enter revision', () async {
      await repo.setBookmark(mcq.id, true);
      expect(await repo.isBookmarked(mcq.id), isTrue);
      expect((await repo.bookmarked()).single.id, mcq.id);
      clock = clock.add(const Duration(days: 1));
      expect((await repo.dueForRevision()).map((q) => q.id), contains(mcq.id));
      await repo.setBookmark(mcq.id, false);
      expect(await repo.bookmarked(), isEmpty);
    });

    test('daily goal is a setting', () async {
      expect(await repo.dailyGoal(), 20);
      await repo.setDailyGoal(30);
      expect((await repo.snapshot()).dailyGoal, 30);
    });
  });

  group('question screen', () {
    setUpAll(loadAppFonts);
    const floor = Duration(milliseconds: 300);

    testWidgets('MCQ: choose, check, result after the floor, solution', (tester) async {
      await loadGrain(tester);
      await tester.pumpWidget(harness(QuestionView(question: mcq, content: c, mode: 'practice', floor: floor)));
      await tester.tap(find.byKey(ValueKey('option-${mcq.options!.correct}')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('check')));
      await tester.pump(floor - const Duration(milliseconds: 50));
      expect(find.text('Correct'), findsNothing, reason: 'no result before the floor');
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Correct'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('solution')));
      await tester.pump();
      expect(find.text('Solution'), findsOneWidget);
    });

    testWidgets('numerical: wrong answer shows the answer; plain Return never reaches the door', (tester) async {
      await loadGrain(tester);
      var doorCalls = 0;
      Future<EntryOutcome> door(String s, {bool reset = false}) async {
        doorCalls++;
        return const EntryOutcome(showsCorrect: false);
      }

      for (var i = 0; i < 50; i++) {
        await tester.pumpWidget(harness(QuestionView(key: ValueKey(i), question: numQ, content: c, mode: 'practice', floor: floor, onEntry: door)));
        await tester.enterText(find.byKey(const ValueKey('answer-field')), '12');
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump(floor);
        await tester.pump(const Duration(milliseconds: 500));
      }
      expect(doorCalls, 0, reason: '7.2a test 6: 50 ordinary submissions are never PIN attempts');
      expect(find.text('Not quite'), findsOneWidget);
      expect(find.textContaining('Answer: 80'), findsOneWidget);
    });

    testWidgets('⌥Return sends the typed value to the door; a wrong PIN looks like a wrong answer at the same time', (tester) async {
      await loadGrain(tester);
      final seen = <String>[];
      Future<EntryOutcome> door(String s, {bool reset = false}) async {
        seen.add(s);
        return const EntryOutcome(showsCorrect: false);
      }

      Future<Duration> timeTo(Future<void> Function() submit) async {
        var waited = Duration.zero;
        await submit();
        while (find.text('Not quite').evaluate().isEmpty) {
          await tester.pump(const Duration(milliseconds: 5));
          waited += const Duration(milliseconds: 5);
          if (waited > const Duration(seconds: 3)) fail('no result');
        }
        return waited;
      }

      await tester.pumpWidget(harness(QuestionView(key: const ValueKey('a'), question: numQ, content: c, mode: 'practice', floor: floor, onEntry: door)));
      await tester.enterText(find.byKey(const ValueKey('answer-field')), '123456');
      final gesture = await timeTo(() async {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      });
      expect(seen, ['123456']);

      await tester.pumpWidget(harness(QuestionView(key: const ValueKey('b'), question: numQ, content: c, mode: 'practice', floor: floor, onEntry: door)));
      await tester.enterText(find.byKey(const ValueKey('answer-field')), '123456');
      final normal = await timeTo(() => tester.sendKeyEvent(LogicalKeyboardKey.enter));
      expect((gesture - normal).inMilliseconds.abs(), lessThanOrEqualTo(5), reason: '7.1: same timing within 5 ms');
    });

    testWidgets('holding Check for 1 s is the gesture (Android); a short tap is an ordinary Check', (tester) async {
      await loadGrain(tester);
      var opened = 0, doorCalls = 0;
      Future<EntryOutcome> door(String s, {bool reset = false}) async {
        doorCalls++;
        return const EntryOutcome(showsCorrect: false, opensRoom: true);
      }

      await tester.pumpWidget(harness(QuestionView(question: numQ, content: c, mode: 'practice', floor: floor, onEntry: door, onOpen: (_) => opened++)));
      await tester.enterText(find.byKey(const ValueKey('answer-field')), '123456');
      await tester.pump();
      final g = await tester.startGesture(tester.getCenter(find.byKey(const ValueKey('check'))));
      await tester.pump(const Duration(milliseconds: 1050));
      await g.up();
      await tester.pump(floor);
      await tester.pump(const Duration(milliseconds: 50));
      expect(doorCalls, 1);
      expect(opened, 1);
      expect(find.text('Not quite'), findsNothing, reason: 'opening leaves the question as it was');
    });
  });
}

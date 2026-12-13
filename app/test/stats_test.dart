import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/practice/analytics.dart';
import 'package:rankwise/practice/db.dart';
import 'package:rankwise/practice/repo.dart';
import 'package:rankwise/ui/screens/practice_filters.dart';
import 'package:rankwise/ui/screens/stats.dart';
import 'package:rankwise/ui/theme.dart';
import 'package:rankwise/design/tokens.g.dart';

import 'support/ui_harness.dart';

Widget harness(Widget child) => MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: (context, c) => RwScope(night: false, child: c!),
      home: child,
    );

void main() {
  final c = loadContent();

  group('filters', () {
    test('each filter narrows the bank exactly', () {
      expect(const PracticeFilter().apply(c, {}), hasLength(c.questions.length));
      final phy = const PracticeFilter(subjectId: 'physics').apply(c, {});
      expect(phy.every((q) => q.unit.startsWith('phy-')), isTrue);
      expect(phy.length, c.questions.where((q) => q.unit.startsWith('phy-')).length);
      final unit = const PracticeFilter(subjectId: 'physics', unitId: 'phy-optics', kind: 'mcq').apply(c, {});
      expect(unit.every((q) => q.unit == 'phy-optics' && !q.isNumerical), isTrue);
      expect(unit, isNotEmpty);
      final hard = const PracticeFilter(difficulty: 3).apply(c, {});
      expect(hard.every((q) => q.difficulty == 3), isTrue);
      final done = {for (final q in phy.take(10)) q.id};
      final fresh = const PracticeFilter(subjectId: 'physics', unattemptedOnly: true).apply(c, done);
      expect(fresh.length, phy.length - 10);
      expect(fresh.any((q) => done.contains(q.id)), isFalse);
    });

    testWidgets('the Practice screen counts matches and starts at most 20', (tester) async {
      tester.view.physicalSize = const Size(2560, 2400);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      List<dynamic>? started;
      await tester.pumpWidget(harness(PracticeScreen(content: c, onStart: (t, qs) => started = [t, qs])));
      expect(find.text('${c.questions.length} questions match'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('f-subject-chemistry')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('f-unit-chem-equilibrium')));
      await tester.pump();
      final n = c.forUnit('chem-equilibrium').length;
      expect(find.text('$n questions match'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('f-start')));
      expect(started![0], 'Equilibrium');
      expect((started![1] as List).length, n > 20 ? 20 : n);
    });
  });

  group('stats', () {
    test('summary, heatmap days and fix set come from recorded attempts only', () async {
      final db = PracticeDb.memory();
      var clock = DateTime(2026, 12, 10, 18);
      final repo = PracticeRepo(db, c, clock: () => clock);
      expect((await repo.stats()).solved, 0);
      final optics = c.forUnit('phy-optics');
      for (var i = 0; i < 6; i++) {
        await repo.record(optics[i], correct: i == 0, timeMs: 30000, mode: 'practice');
      }
      clock = DateTime(2026, 12, 12, 18);
      final eq = c.forUnit('chem-equilibrium');
      await repo.record(eq[0], correct: true, timeMs: 60000, mode: 'practice');
      final s = await repo.stats();
      expect(s.solved, 7);
      expect(s.correct, 2);
      expect(s.timeMs, 240000);
      expect(s.days, 2);
      expect(s.perDaySubject[dayIndex(DateTime(2026, 12, 10))], {'physics': 6});
      expect(s.perDaySubject[dayIndex(DateTime(2026, 12, 12))], {'chemistry': 1});
      expect(await repo.weakUnits(), ['phy-optics']);
      final fix = await repo.fixSet('phy-optics');
      expect(fix.length, optics.length.clamp(0, 10));
      // Unattempted first, then the five answered wrong; the one answered right comes last.
      expect(fix.take(optics.length - 6).every((q) => !optics.take(6).contains(q)), isTrue);
      await db.close();
    });

    testWidgets('heatmap colours a day by its main subject and its count', (tester) async {
      final today = dayIndex(DateTime(2026, 12, 13));
      await tester.pumpWidget(harness(Heatmap(today: today, perDaySubject: {
        today: {'physics': 12, 'maths': 2},
        today - 1: {'chemistry': 3},
      })));
      Color colour(int d) => ((tester.widget<Container>(find.byKey(ValueKey('heat-$d')))).decoration as ShapeDecoration).color!;
      expect(colour(today), paletteLight.hue(subjectHue('physics')).c700);
      expect(colour(today - 1), paletteLight.hue(subjectHue('chemistry')).c100);
      expect(colour(today - 2), paletteLight.paperSunken);
    });
  });
}

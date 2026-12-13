import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/ui/app.dart';
import 'package:rankwise/ui/screens/design_sheet.dart';
import 'package:rankwise/ui/shell.dart';
import 'package:rankwise/ui/theme.dart';
import 'package:rankwise/ui/widgets/paper.dart';

import 'support/ui_harness.dart';

/// Snapshot tests (5.12 item 13): the design sheet and the main Practice screens in Day and Night.
/// The PNGs are copied to docs/review/ by tools/export_review.sh. Regenerate deliberately with --update-goldens.
void main() {
  setUpAll(loadAppFonts);
  final now = DateTime(2026, 12, 13, 9, 30);

  Future<void> mount(WidgetTester tester, Size size, Widget app) async {
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await loadGrain(tester);
    await tester.pumpWidget(SizedBox.expand(key: const ValueKey('shot'), child: app));
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> shot(WidgetTester tester, Size size, Widget app, String name) async {
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await loadGrain(tester);
    await tester.pumpWidget(SizedBox.expand(key: const ValueKey('shot'), child: app));
    await tester.pump(const Duration(seconds: 1));
    await expectLater(find.byKey(const ValueKey('shot')), matchesGoldenFile('goldens/$name.png'));
  }

  for (final night in [false, true]) {
    final mode = night ? 'night' : 'day';

    testWidgets('design sheet $mode', (tester) async {
      await shot(
        tester,
        const Size(1440, 2440),
        Directionality(
          textDirection: TextDirection.ltr,
          child: RwScope(night: night, child: const Paper(child: DesignSheet(animate: false, scrollable: false))),
        ),
        'design_sheet_$mode',
      );
    });

    testWidgets('today $mode', (tester) async {
      await shot(tester, const Size(1280, 860),
          RankwiseApp(content: loadContent(), appearance: night ? Appearance.night : Appearance.day, now: now), 'today_$mode');
    });
  }

  testWidgets('today android day', (tester) async {
    await shot(tester, const Size(412, 915), RankwiseApp(content: loadContent(), appearance: Appearance.day, now: now), 'today_android_day');
  });

  testWidgets('question day', (tester) async {
    final c = loadContent();
    final q = c.questions.firstWhere((q) => q.id == 'phy-rotational-motion-03');
    await mount(tester, const Size(1280, 860), RankwiseApp(content: c, appearance: Appearance.day, now: now));
    // The question itself, mid-answer, inside the shell.
    final shell = tester.state<PracticeShellState>(find.byType(PracticeShell));
    shell.startSession('Rotational Motion', [q, ...c.forUnit(q.unit).where((x) => x.id != q.id)], 'practice');
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.byKey(const ValueKey('option-1')));
    await tester.pump(const Duration(milliseconds: 300));
    await expectLater(find.byKey(const ValueKey('shot')), matchesGoldenFile('goldens/question_day.png'));
  });

  testWidgets('numerical question night, answered wrong with the solution open', (tester) async {
    final c = loadContent();
    final q = c.questions.firstWhere((q) => q.id == 'phy-thermodynamics-03');
    await mount(tester, const Size(1280, 860), RankwiseApp(content: c, appearance: Appearance.night, now: now));
    tester.state<PracticeShellState>(find.byType(PracticeShell)).startSession('Thermodynamics', [q], 'practice');
    await tester.pump(const Duration(milliseconds: 600));
    await tester.enterText(find.byKey(const ValueKey('answer-field')), '1500');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('check')));
    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.byKey(const ValueKey('solution')));
    await tester.pump(const Duration(milliseconds: 600));
    await expectLater(find.byKey(const ValueKey('shot')), matchesGoldenFile('goldens/question_night.png'));
  });

  testWidgets('chapters day', (tester) async {
    await shot(tester, const Size(1280, 860),
        RankwiseApp(content: loadContent(), appearance: Appearance.day, now: now, initial: Section.chapters), 'chapters_day');
  });

  testWidgets('formula sheets night', (tester) async {
    await shot(tester, const Size(1280, 860),
        RankwiseApp(content: loadContent(), appearance: Appearance.night, now: now, initial: Section.formulas), 'formulas_night');
  });
}

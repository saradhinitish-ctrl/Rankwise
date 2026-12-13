import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/practice/db.dart';
import 'package:rankwise/practice/mock.dart';
import 'package:rankwise/practice/repo.dart';
import 'package:rankwise/ui/app.dart';
import 'package:rankwise/ui/screens/formula_sheets.dart';
import 'package:rankwise/ui/screens/question.dart';
import 'package:rankwise/ui/screens/tests.dart';
import 'package:rankwise/ui/shell.dart';
import 'package:rankwise/ui/theme.dart';
import 'support/ui_harness.dart';

/// 14.1: tapping a reminder opens exactly the Practice screen it names, so it is safe in front of anyone.
void main() {
  final now = DateTime(2026, 12, 13, 20);

  Future<(ValueNotifier<String?>, PracticeRepo)> mount(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 860) * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await loadGrain(tester);
    final c = loadContent();
    final repo = PracticeRepo(PracticeDb.memory(), c, clock: () => now);
    addTearDown(repo.db.close);
    final routes = ValueNotifier<String?>(null);
    await tester.pumpWidget(RankwiseApp(content: c, repo: repo, now: now, appearance: Appearance.day, routes: routes));
    await tester.pump(const Duration(milliseconds: 500));
    return (routes, repo);
  }

  Future<void> go(WidgetTester tester, ValueNotifier<String?> routes, String r) async {
    routes.value = r;
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump(const Duration(milliseconds: 600));
  }

  testWidgets('formulas:<unit> opens that formula sheet', (tester) async {
    final (routes, _) = await mount(tester);
    await go(tester, routes, 'formulas:phy-optics');
    final s = tester.widget<FormulaSheetsScreen>(find.byType(FormulaSheetsScreen));
    expect(s.initialUnit, 'phy-optics');
    expect(find.text('Optics'), findsWidgets);
  });

  testWidgets('unit:<id> starts that chapter; question:<id> shows that question; daily starts today\'s set', (tester) async {
    final c = loadContent();
    final (routes, _) = await mount(tester);
    await go(tester, routes, 'unit:phy-current-electricity');
    var s = tester.widget<QuestionSession>(find.byType(QuestionSession));
    expect(s.title, 'Current Electricity');
    expect(s.questions.every((q) => q.unit == 'phy-current-electricity'), isTrue);

    final q = c.forUnit('chem-kinetics').first;
    await go(tester, routes, 'question:${q.id}');
    s = tester.widget<QuestionSession>(find.byType(QuestionSession));
    expect(s.questions.single.id, q.id);

    await go(tester, routes, 'daily');
    s = tester.widget<QuestionSession>(find.byType(QuestionSession));
    expect([for (final x in s.questions) x.id], [for (final x in c.dailySet(now)) x.id]);
    expect(tester.state<PracticeShellState>(find.byType(PracticeShell)).section, Section.today);
  });

  testWidgets('mock:<paper> opens that saved result', (tester) async {
    final (routes, repo) = await mount(tester);
    final paper = MockLibrary(loadContent()).papers.first;
    final attempt = MockAttempt(paper);
    await tester.runAsync(() => repo.saveMock(paper, attempt.score(), started: now.subtract(const Duration(hours: 3))));
    await go(tester, routes, 'mock:${paper.id}');
    expect(tester.widget<MockResultScreen>(find.byType(MockResultScreen)).paper.id, paper.id);
  });

  testWidgets('today and unknown routes land on Today', (tester) async {
    final (routes, _) = await mount(tester);
    await go(tester, routes, 'unit:nope');
    expect(tester.state<PracticeShellState>(find.byType(PracticeShell)).section, Section.today);
  });
}

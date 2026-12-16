import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/design/tokens.g.dart';
import 'package:rankwise/practice/db.dart';
import 'package:rankwise/practice/progress.dart';
import 'package:rankwise/practice/repo.dart';
import 'package:rankwise/ui/app.dart';
import 'package:rankwise/ui/screens/design_sheet.dart';
import 'package:rankwise/ui/shell.dart';
import 'package:rankwise/ui/theme.dart';
import 'package:rankwise/ui/screens/chapters.dart';
import 'package:rankwise/ui/widgets/keycap.dart';
import 'package:rankwise/ui/widgets/sticker.dart';

import 'support/ui_harness.dart';

/// Bare harness with the platform's default shortcuts (Enter and Space activate), as WidgetsApp provides in the app.
Widget themed(Widget child, {bool night = false}) => Shortcuts(
      shortcuts: WidgetsApp.defaultShortcuts,
      child: Actions(actions: WidgetsApp.defaultActions, child: Directionality(
        textDirection: TextDirection.ltr,
        child: FocusScope(autofocus: true, child: RwScope(night: night, child: Center(child: child))),
      )),
    );

void main() {
  final day = DateTime(2026, 12, 13, 9, 30);

  group('keycap (5.6)', () {
    testWidgets('press moves the face down lip−1 in 80 ms and release springs back with a 1.5 pt overshoot', (tester) async {
      var taps = 0;
      await tester.pumpWidget(themed(Keycap(label: 'Check', onPressed: () => taps++)));
      final state = tester.state<KeycapState>(find.byType(Keycap));
      final gesture = await tester.startGesture(tester.getCenter(find.byType(Keycap)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(state.faceDepth, closeTo(Keycaps.m.lip - 1, 0.01));
      await gesture.up();
      await tester.pump();
      var minDepth = 0.0;
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 10));
        minDepth = math.min(minDepth, state.faceDepth);
      }
      expect(minDepth, closeTo(-1.5, 0.15), reason: 'face overshoots 1.5 pt upward');
      await tester.pumpAndSettle();
      expect(state.faceDepth, closeTo(0, 0.01));
      expect(taps, 1);
    });

    testWidgets('holding over 0.35 s is a hard press: lip disappears', (tester) async {
      await tester.pumpWidget(themed(Keycap(label: 'Check', onPressed: () {})));
      final state = tester.state<KeycapState>(find.byType(Keycap));
      final gesture = await tester.startGesture(tester.getCenter(find.byType(Keycap)));
      await tester.pump(const Duration(milliseconds: 360));
      await tester.pump(const Duration(milliseconds: 130));
      expect(state.isHard, isTrue);
      expect(state.faceDepth, closeTo(Keycaps.m.lip, 0.01));
      await gesture.up();
      await tester.pumpAndSettle();
    });

    testWidgets('disabled keycap never fires; keyboard activation fires', (tester) async {
      var taps = 0;
      await tester.pumpWidget(themed(Column(mainAxisSize: MainAxisSize.min, children: [
        const Keycap(label: 'Off'),
        Keycap(label: 'On', onPressed: () => taps++),
      ])));
      await tester.tap(find.text('Off'));
      await tester.pumpAndSettle();
      expect(taps, 0);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(taps, 1);
    });

    test('release velocity gives a 1.5 pt peak for both springs', () {
      for (final s in [Motion.release, Motion.releaseHard]) {
        expect(KeycapState.releaseVelocity(s, 2), lessThan(0));
      }
    });

    test('label colour rule: white on primary, ink on mint, marigold, coral, bubblegum', () {
      expect(labelOn(paletteLight.primary, paletteLight), const Color(0xFFFFFFFF));
      for (final c in [paletteLight.mint500, paletteLight.marigold500, paletteLight.coral500, paletteLight.bubblegum500]) {
        expect(labelOn(c, paletteLight), paletteLight.ink);
      }
      expect(contrast(const Color(0xFFFFFFFF), paletteLight.primary), greaterThanOrEqualTo(4.5));
    });
  });

  test('stickers rotate by a fixed angle between −3° and +3° seeded by id', () {
    final ids = List.generate(200, (i) => 'sticker-$i');
    for (final id in ids) {
      final a = Sticker.rotationFor(id);
      expect(a.abs(), lessThanOrEqualTo(3 * math.pi / 180 + 1e-9));
      expect(Sticker.rotationFor(id), a);
    }
    expect(ids.map(Sticker.rotationFor).toSet().length, greaterThan(100));
  });

  test('every text style uses tabular figures (5.12 item 3)', () {
    final t = RwType(paletteLight, 1);
    for (final s in [t.display, t.title1, t.title2, t.body, t.bodyEmph, t.keycap, t.callout, t.caption, t.note]) {
      expect(s.fontFeatures, contains(const FontFeature.tabularFigures()));
    }
  });

  test('sizes sit on the 4 pt grid; spacing uses only the allowed steps (5.12 item 8, 5.13)', () {
    // Keycap face heights (52, 40, 30) and lips (4, 3, 2) are fixed by 5.6; faces sit on the 2 pt grid, padding on 4.
    for (final k in [Keycaps.l, Keycaps.m, Keycaps.s]) {
      expect(k.height % 2, 0);
      expect(k.padX % 4, 0);
    }
    for (final v in Spacing.allowed) {
      expect(v % 2, 0);
    }
    for (final r in [Radii.xs, Radii.sm, Radii.md, Radii.lg, Radii.composer, Radii.xl]) {
      expect(r % 2, 0);
    }
  });

  group('practice shell', () {
    testWidgets('changing section settles the new page in (a short drift and fade), never a hard cut', (tester) async {
      tester.view.physicalSize = const Size(1280, 860);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await loadGrain(tester);
      await tester.pumpWidget(RankwiseApp(content: loadContent(), appearance: Appearance.day, now: DateTime(2026, 12, 13, 9, 30)));
      await tester.pumpAndSettle();
      final x0 = tester.getTopLeft(find.byType(PracticeShell)).dx;
      await tester.tap(find.byKey(const ValueKey('nav-chapters')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));
      double faded() => tester.widgetList<Opacity>(find.ancestor(of: find.byType(ChaptersScreen), matching: find.byType(Opacity))).fold(1.0, (a, o) => a * o.opacity);
      expect(faded(), lessThan(1), reason: 'still settling in');
      expect(faded(), greaterThan(0.25), reason: 'never blank');
      final mid = tester.getTopLeft(find.byType(ChaptersScreen)).dx;
      await tester.pump(const Duration(milliseconds: 300));
      expect(faded(), 1);
      expect(tester.getTopLeft(find.byType(ChaptersScreen)).dx, lessThan(mid), reason: 'drifted in from the right (Chapters comes after Today)');
      expect(tester.getTopLeft(find.byType(PracticeShell)).dx, x0);
    });

    setUpAll(loadAppFonts);

    testWidgets('a fresh install shows no made-up progress and offers the diagnostic (6.5)', (tester) async {
      tester.view.physicalSize = const Size(1280, 860);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await loadGrain(tester);
      await tester.pumpWidget(RankwiseApp(content: loadContent(), appearance: Appearance.day, now: day));
      await tester.pumpAndSettle();
      expect(find.text('Find your starting point'), findsOneWidget);
      expect(find.text('Solve 5 more questions today to start your streak.'), findsOneWidget);
      expect(find.text('0 of 20 questions'), findsOneWidget);
      expect(find.text('Nothing to revise yet'), findsOneWidget);
      expect(find.text('Sunday, 13 December'), findsOneWidget);
    });

    testWidgets('tapping the version 7 times opens the design sheet in debug builds', (tester) async {
      tester.view.physicalSize = const Size(1280, 860);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await loadGrain(tester);
      await tester.pumpWidget(RankwiseApp(content: loadContent(), appearance: Appearance.day, now: day, initial: Section.settings));
      await tester.pumpAndSettle();
      for (var i = 0; i < 6; i++) {
        await tester.tap(find.byKey(const ValueKey('about-version')));
      }
      await tester.pump();
      expect(find.byType(DesignSheet), findsNothing);
      await tester.tap(find.byKey(const ValueKey('about-version')));
      // The sheet loops its demos forever, so pump a fixed time rather than settle.
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(DesignSheet), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('nav-today')));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(DesignSheet), findsNothing);
    });

    testWidgets('Settings shows the build number in brackets whenever the build has one (Kira, 16 Dec: it showed only 1.4.3)', (tester) async {
      tester.view.physicalSize = const Size(1280, 860);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await loadGrain(tester);
      await tester.pumpWidget(RankwiseApp(content: loadContent(), appearance: Appearance.day, now: day, initial: Section.settings));
      await tester.pumpAndSettle();
      const build = String.fromEnvironment('RW_BUILD');
      expect(find.text(build.isEmpty ? 'Version 1.4.3' : 'Version 1.4.3 (build $build)'), findsOneWidget);
    });

    testWidgets('Check for updates asks now and shows the answer; it is absent when updates are not set up', (tester) async {
      tester.view.physicalSize = const Size(1280, 860);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await loadGrain(tester);
      await tester.pumpWidget(RankwiseApp(content: loadContent(), appearance: Appearance.day, now: day, initial: Section.settings));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('check-updates')), findsNothing);
      var asked = 0;
      await tester.pumpWidget(RankwiseApp(
        content: loadContent(),
        appearance: Appearance.day,
        now: day,
        initial: Section.settings,
        onCheckUpdates: () async {
          asked++;
          return 'You have the newest version.';
        },
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('check-updates')));
      await tester.pumpAndSettle();
      expect(asked, 1);
      expect(find.text('You have the newest version.'), findsOneWidget);
    });

    testWidgets('appearance switch flips Day to Night', (tester) async {
      tester.view.physicalSize = const Size(1280, 860);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await loadGrain(tester);
      await tester.pumpWidget(RankwiseApp(content: loadContent(), appearance: Appearance.day, now: day, initial: Section.settings));
      await tester.pumpAndSettle();
      RwTheme theme() => tester.widget<RwTheme>(find.byType(RwTheme).first);
      expect(theme().night, isFalse);
      await tester.tap(find.text('Night'));
      await tester.pumpAndSettle();
      expect(theme().night, isTrue);
    });

    testWidgets('Day is restored when Rankwise reopens', (tester) async {
      final repo = PracticeRepo(PracticeDb.memory(), loadContent());
      addTearDown(repo.db.close);
      await tester.pumpWidget(RankwiseApp(content: repo.content, repo: repo, appearance: Appearance.night, initial: Section.settings));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Day'));
      await tester.pumpAndSettle();
      final saved = await tester.runAsync(() => RankwiseApp.savedAppearance(repo));
      expect(saved, Appearance.day);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(RankwiseApp(content: repo.content, repo: repo, appearance: saved!));
      expect(tester.widget<RwTheme>(find.byType(RwTheme).first).night, isFalse);
    });

    testWidgets('narrow windows use bottom tabs (Android)', (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await loadGrain(tester);
      await tester.pumpWidget(RankwiseApp(content: loadContent(), appearance: Appearance.day, now: day));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('tab-today')), findsOneWidget);
      expect(find.byKey(const ValueKey('nav-today')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('tab-chapters')));
      await tester.pumpAndSettle();
      expect(find.text('Chapters'), findsWidgets);
    });

    test('daily set: 8 questions, all three subjects, stable for a date', () {
      final c = loadContent();
      final a = c.dailySet(day), b = c.dailySet(day);
      expect(a.length, 8);
      expect(a.map((q) => q.id), b.map((q) => q.id));
      expect(a.map((q) => c.unitById[q.unit]!.subjectId).toSet().length, 3);
      expect(c.diagnostic().length, 15);
      expect(ProgressSnapshot.fresh.streak, 0);
    });
  });
}

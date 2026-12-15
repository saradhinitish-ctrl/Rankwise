import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:rankwise/margin/desk_session.dart';
import 'package:rankwise/ui/margin/desk_host.dart';
import 'package:rankwise/ui/theme.dart';
import 'package:rankwise/ui/app.dart';
import 'package:rankwise/vault/entry_gate.dart';

import 'support/ui_harness.dart';

/// Shift+Z (Kira, 14 December; first Shift+Z): the open private area becomes a left panel a quarter of the window wide,
/// with Practice usable beside it; Shift+Z again closes it. It does nothing while the area is closed, and typing a
/// capital Z never counts.
void main() {
  setUpAll(loadAppFonts);
  final now = DateTime(2026, 12, 14, 9, 30);

  Future<void> mount(WidgetTester tester, {EntryOutcome? opened, Future<EntryOutcome?> Function()? quick, double width = 1600}) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    tester.view.physicalSize = Size(width, 900) * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await loadGrain(tester);
    await tester.pumpWidget(RankwiseApp(
      content: loadContent(),
      now: now,
      initiallyOpened: opened,
      quickOpen: quick,
      privateBuilder: (context, outcome, close) => const SizedBox.expand(key: ValueKey('area')),
    ));
    await tester.pump(const Duration(seconds: 1));
  }

  var t = DateTime(2026, 12, 14, 9, 30);
  setUp(() => RankwiseAppSide.clock = () => t);
  tearDown(() => RankwiseAppSide.clock = DateTime.now);

  Future<void> shiftZ(WidgetTester tester, {Duration held = const Duration(milliseconds: 400), bool a = false}) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft, physicalKey: PhysicalKeyboardKey.shiftLeft);
    t = t.add(held);
    await tester.sendKeyEvent(a ? LogicalKeyboardKey.keyA : LogicalKeyboardKey.keyZ,
        physicalKey: a ? PhysicalKeyboardKey.keyA : PhysicalKeyboardKey.keyZ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft, physicalKey: PhysicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
  }

  testWidgets('opened with the PIN (full screen), Shift+Z moves it into the quarter panel, and Shift+Z again closes it', (tester) async {
    await mount(tester, opened: const EntryOutcome(showsCorrect: false, opensRoom: true));
    expect(tester.getSize(find.byKey(const ValueKey('area'))).width, 1600);

    await shiftZ(tester);
    final r = tester.getRect(find.byKey(const ValueKey('area')));
    expect(r.left, 0);
    expect(r.width, 400);
    expect(r.height, 900);
    // Practice is reachable beside the panel.
    expect(tester.hitTestOnBinding(const Offset(1000, 450)).path.any((e) => e.target is RenderBox && (e.target as RenderBox).size.width == 400), isFalse);

    await shiftZ(tester);
    expect(find.byKey(const ValueKey('area'), skipOffstage: false), findsNothing, reason: 'closed and locked, never back to full');
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('from Practice, Shift+Z opens the same area as the quarter panel without a PIN, and Shift+Z closes it', (tester) async {
    var asked = 0;
    await mount(tester, quick: () async {
      asked++;
      return const EntryOutcome(showsCorrect: false, opensRoom: true);
    });
    expect(find.byKey(const ValueKey('area')), findsNothing);
    await shiftZ(tester);
    expect(asked, 1);
    final r = tester.getRect(find.byKey(const ValueKey('area')));
    expect(r.width, 400);
    expect(r.left, 0);
    await shiftZ(tester);
    expect(find.byKey(const ValueKey('area'), skipOffstage: false), findsNothing);
    await shiftZ(tester);
    expect(tester.getSize(find.byKey(const ValueKey('area'))).width, 400, reason: 'and opens again');
    debugDefaultTargetPlatformOverride = null;
  });

  Future<void> shiftA(WidgetTester tester, {Duration held = const Duration(milliseconds: 400)}) =>
      shiftZ(tester, held: held, a: true);

  testWidgets('from Practice, Shift+A opens the area full screen without a PIN, and Shift+A again closes it (Kira, 15 Dec)', (tester) async {
    var asked = 0;
    await mount(tester, quick: () async {
      asked++;
      return const EntryOutcome(showsCorrect: false, opensRoom: true);
    });
    await shiftA(tester);
    expect(asked, 1);
    expect(tester.getSize(find.byKey(const ValueKey('area'))).width, 1600);
    await shiftA(tester);
    expect(find.byKey(const ValueKey('area'), skipOffstage: false), findsNothing, reason: 'closed and locked');
    await shiftA(tester);
    expect(tester.getSize(find.byKey(const ValueKey('area'))).width, 1600, reason: 'and opens again');
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('Shift+Z and Shift+A switch between the quarter panel and full screen', (tester) async {
    await mount(tester, quick: () async => const EntryOutcome(showsCorrect: false, opensRoom: true));
    await shiftZ(tester);
    expect(tester.getSize(find.byKey(const ValueKey('area'))).width, 400);
    await shiftA(tester);
    expect(tester.getSize(find.byKey(const ValueKey('area'))).width, 1600, reason: 'panel → full');
    await shiftZ(tester);
    expect(tester.getSize(find.byKey(const ValueKey('area'))).width, 400, reason: 'full → panel');
    await shiftZ(tester);
    expect(find.byKey(const ValueKey('area'), skipOffstage: false), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('before a PIN has ever opened it on this device, or after a panic drop, Shift+A does nothing', (tester) async {
    await mount(tester, quick: () async => null);
    await shiftA(tester);
    expect(find.byKey(const ValueKey('area'), skipOffstage: false), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('typing a capital A does not open or close it', (tester) async {
    await mount(tester, opened: const EntryOutcome(showsCorrect: false, opensRoom: true));
    await shiftA(tester, held: const Duration(milliseconds: 40));
    expect(tester.getSize(find.byKey(const ValueKey('area'))).width, 1600);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('before a PIN has ever opened it on this device, Shift+Z does nothing', (tester) async {
    await mount(tester, quick: () async => null);
    await shiftZ(tester);
    expect(find.byKey(const ValueKey('area'), skipOffstage: false), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('Space+M, the old keys, no longer does anything', (tester) async {
    await mount(tester, opened: const EntryOutcome(showsCorrect: false, opensRoom: true));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.space, physicalKey: PhysicalKeyboardKey.space);
    t = t.add(const Duration(milliseconds: 400));
    await tester.sendKeyEvent(LogicalKeyboardKey.keyM, physicalKey: PhysicalKeyboardKey.keyM);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.space, physicalKey: PhysicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byKey(const ValueKey('area'))).width, 1600);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('typing a capital Z does not toggle it', (tester) async {
    await mount(tester, opened: const EntryOutcome(showsCorrect: false, opensRoom: true));
    await shiftZ(tester, held: const Duration(milliseconds: 40));
    expect(tester.getSize(find.byKey(const ValueKey('area'))).width, 1600);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('the waiting screen with the invite code fits the quarter panel', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    tester.view.physicalSize = const Size(340, 900) * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await loadGrain(tester);
    final s = DeskSession(dir: Directory.systemTemp, key: Uint8List(32), config: null)
      ..step = DeskStep.waiting
      ..code = '4029157382640517';
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: (context, c) => RwScope(night: true, child: c!),
      home: DeskHost(session: s, onLock: () {}),
    ));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('pair-code')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    s.dispose();
    debugDefaultTargetPlatformOverride = null;
  });

  test('the panel is a quarter of the window, never narrower than 340, never more than half', () {
    expect(RankwiseAppSide.width(1600), 400);
    expect(RankwiseAppSide.width(1000), 340);
    expect(RankwiseAppSide.width(600), 300);
  });

  testWidgets('Practice sits beside the quarter panel without overlap, at a big and a small window', (tester) async {
    for (final w in [1600.0, 975.0]) {
      await mount(tester, opened: const EntryOutcome(showsCorrect: false, opensRoom: true), width: w);
      await shiftZ(tester);
      final panel = tester.getRect(find.byKey(const ValueKey('area')));
      final practice = tester.getRect(find.byKey(const ValueKey('practice-frame')));
      expect(panel.width, RankwiseAppSide.width(w));
      expect(practice.left, panel.right, reason: 'no overlap at $w');
      expect(practice.right, w);
      expect(tester.takeException(), isNull, reason: 'Practice lays out in the narrower space at $w');
      await tester.pumpWidget(const SizedBox());
    }
    debugDefaultTargetPlatformOverride = null;
  });
}

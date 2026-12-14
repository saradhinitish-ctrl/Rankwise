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

/// Space+M (Kira, 14 December; first Space+M): the open private area becomes a left panel a quarter of the window wide,
/// with Practice usable beside it; Space+M again brings it back full size. It does nothing while the area is closed,
/// and a quick " m" while typing never counts.
void main() {
  setUpAll(loadAppFonts);
  final now = DateTime(2026, 12, 14, 9, 30);

  Future<void> mount(WidgetTester tester, {EntryOutcome? opened}) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    tester.view.physicalSize = const Size(1600, 900) * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await loadGrain(tester);
    await tester.pumpWidget(RankwiseApp(
      content: loadContent(),
      now: now,
      initiallyOpened: opened,
      privateBuilder: (context, outcome, close) => const SizedBox.expand(key: ValueKey('area')),
    ));
    await tester.pump(const Duration(seconds: 1));
  }

  var t = DateTime(2026, 12, 14, 9, 30);
  setUp(() => RankwiseAppSide.clock = () => t);
  tearDown(() => RankwiseAppSide.clock = DateTime.now);

  Future<void> spaceM(WidgetTester tester, {Duration held = const Duration(milliseconds: 400)}) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.space, physicalKey: PhysicalKeyboardKey.space);
    t = t.add(held);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyM, physicalKey: PhysicalKeyboardKey.keyM);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.space, physicalKey: PhysicalKeyboardKey.space);
    await tester.pumpAndSettle();
  }

  testWidgets('Space+M shrinks the open area to a quarter on the left, and Space+M again restores it', (tester) async {
    await mount(tester, opened: const EntryOutcome(showsCorrect: false, opensRoom: true));
    expect(tester.getSize(find.byKey(const ValueKey('area'))).width, 1600);

    await spaceM(tester);
    final r = tester.getRect(find.byKey(const ValueKey('area')));
    expect(r.left, 0);
    expect(r.width, 400);
    expect(r.height, 900);
    // Practice is reachable beside the panel.
    expect(tester.hitTestOnBinding(const Offset(1000, 450)).path.any((e) => e.target is RenderBox && (e.target as RenderBox).size.width == 400), isFalse);

    // Space+M again closes the panel: never back to full size. Practice has the whole window.
    await spaceM(tester);
    expect(find.byKey(const ValueKey('area')), findsNothing);
    expect(find.byKey(const ValueKey('area'), skipOffstage: false), findsOneWidget, reason: 'still unlocked, only hidden');

    // And again: the quarter panel is back at once, no PIN.
    await spaceM(tester);
    final back = tester.getRect(find.byKey(const ValueKey('area')));
    expect(back.width, 400);
    expect(back.left, 0);

    await spaceM(tester);
    await spaceM(tester);
    expect(tester.getSize(find.byKey(const ValueKey('area'))).width, 400, reason: 'it cycles panel ↔ hidden, never full');
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('once the area is locked, Space+M no longer brings it back', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    tester.view.physicalSize = const Size(1600, 900) * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await loadGrain(tester);
    final lock = ValueNotifier<int>(0);
    await tester.pumpWidget(RankwiseApp(
      content: loadContent(),
      now: now,
      closePrivate: lock,
      initiallyOpened: const EntryOutcome(showsCorrect: false, opensRoom: true),
      privateBuilder: (context, outcome, close) => const SizedBox.expand(key: ValueKey('area')),
    ));
    await tester.pump(const Duration(seconds: 1));
    await spaceM(tester);
    await spaceM(tester); // hidden
    lock.value++; // auto-lock, quick hide, lock button or quit
    await tester.pumpAndSettle();
    await spaceM(tester);
    expect(find.byKey(const ValueKey('area'), skipOffstage: false), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('Space+M does nothing while the area is closed', (tester) async {
    await mount(tester);
    await spaceM(tester);
    expect(find.byKey(const ValueKey('area')), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('a quick space then m while typing does not toggle it', (tester) async {
    await mount(tester, opened: const EntryOutcome(showsCorrect: false, opensRoom: true));
    await spaceM(tester, held: const Duration(milliseconds: 40));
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

  test('the panel is a quarter of the window, never narrower than 340', () {
    expect(RankwiseAppSide.width(1600), 400);
    expect(RankwiseAppSide.width(1000), 340);
  });
}

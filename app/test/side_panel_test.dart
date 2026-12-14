import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/ui/app.dart';
import 'package:rankwise/vault/entry_gate.dart';

import 'support/ui_harness.dart';

/// ⌥M (Kira, 14 December): the open private area becomes a left panel a quarter of the window wide, with Practice
/// usable beside it; ⌥M again brings it back full size. It does nothing while the area is closed.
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

  Future<void> optionM(WidgetTester tester) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyM, physicalKey: PhysicalKeyboardKey.keyM);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.pumpAndSettle();
  }

  testWidgets('⌥M shrinks the open area to a quarter on the left, and ⌥M again restores it', (tester) async {
    await mount(tester, opened: const EntryOutcome(showsCorrect: false, opensRoom: true));
    expect(tester.getSize(find.byKey(const ValueKey('area'))).width, 1600);

    await optionM(tester);
    final r = tester.getRect(find.byKey(const ValueKey('area')));
    expect(r.left, 0);
    expect(r.width, 400);
    expect(r.height, 900);
    // Practice is reachable beside the panel.
    expect(tester.hitTestOnBinding(const Offset(1000, 450)).path.any((e) => e.target is RenderBox && (e.target as RenderBox).size.width == 400), isFalse);

    await optionM(tester);
    expect(tester.getSize(find.byKey(const ValueKey('area'))).width, 1600);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('⌥M does nothing while the area is closed', (tester) async {
    await mount(tester);
    await optionM(tester);
    expect(find.byKey(const ValueKey('area')), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });

  test('the panel is a quarter of the window, never narrower than 340', () {
    expect(RankwiseAppSide.width(1600), 400);
    expect(RankwiseAppSide.width(1000), 340);
  });
}

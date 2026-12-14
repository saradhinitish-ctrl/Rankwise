import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/margin/desk_session.dart';
import 'package:rankwise/ui/app.dart';
import 'package:rankwise/ui/margin/desk_host.dart';
import 'package:rankwise/ui/shell.dart';
import 'package:rankwise/vault/entry_gate.dart';

import 'support/ui_harness.dart';

const title = ValueKey('today-title');
const todayTab = ValueKey('tab-today');
const pinField = ValueKey('today-pin');

class _Desk extends DeskSession {
  _Desk(this.savedStep) : super(dir: Directory('unused'), key: Uint8List(32), config: null);

  final DeskStep savedStep;
  int invitations = 0;

  @override
  Future<void> open() async {
    step = savedStep;
    if (step == DeskStep.waiting) code = '4444333322221111';
  }

  @override
  Future<void> invite() async {
    invitations++;
    step = DeskStep.waiting;
    code = '1111222233334444';
    notifyListeners();
  }
}

void main() {
  void phone(WidgetTester tester) {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 780);
    tester.view.padding = const FakeViewPadding(top: 42, bottom: 24);
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
      tester.view.reset();
    });
  }

  Future<void> hold(WidgetTester tester, Key key, Duration time) async {
    final gesture = await tester.startGesture(tester.getCenter(find.byKey(key)));
    await tester.pump(time);
    await gesture.up();
    await tester.pumpAndSettle();
  }

  Widget app(_Desk desk, List<String> attempts, {Section initial = Section.today}) => RankwiseApp(
        content: loadContent(),
        now: DateTime(2026, 12, 14),
        initial: initial,
        onEntry: (pin, {bool reset = false}) async {
          attempts.add(pin);
          return EntryOutcome(showsCorrect: false, opensRoom: pin == '123456');
        },
        privateBuilder: (context, outcome, close) => DeskLoader(
          create: () => desk,
          onLock: close,
          startInvite: outcome.startInvite,
        ),
      );

  testWidgets('Today respects the status bar and a full hold is needed to enter a PIN', (tester) async {
    phone(tester);
    final desk = _Desk(DeskStep.welcome);
    final attempts = <String>[];
    await tester.pumpWidget(app(desk, attempts));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byKey(title)).dy, greaterThanOrEqualTo(70));
    expect(find.text('Monday, 14 December'), findsOneWidget);

    await hold(tester, title, const Duration(milliseconds: 2999));
    expect(find.byKey(pinField), findsNothing);
    final swipe = await tester.startGesture(tester.getCenter(find.byKey(title)));
    await swipe.moveBy(const Offset(0, -65));
    await tester.pump(const Duration(seconds: 3));
    await swipe.up();
    await tester.pumpAndSettle();
    expect(find.byKey(pinField), findsNothing);

    await hold(tester, todayTab, const Duration(seconds: 3));
    await tester.enterText(find.byKey(pinField), '123');
    await tester.tap(find.text('Continue').last);
    await tester.pumpAndSettle();
    expect(attempts, isEmpty);

    await tester.enterText(find.byKey(pinField), '000000');
    await tester.tap(find.text('Continue').last);
    await tester.pumpAndSettle();
    expect(find.text('Couldn’t open with that PIN.'), findsOneWidget);
    expect(desk.invitations, 0);

    await tester.enterText(find.byKey(pinField), '123456');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(attempts, ['000000', '123456']);
    expect(find.text('Waiting'), findsOneWidget);
    expect(desk.invitations, 1);
  });

  testWidgets('holding the Today tab preserves an existing invitation', (tester) async {
    phone(tester);
    final desk = _Desk(DeskStep.waiting);
    await tester.pumpWidget(app(desk, [], initial: Section.settings));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(todayTab));
    await tester.pumpAndSettle();
    expect(find.byKey(title), findsOneWidget);
    expect(find.byKey(pinField), findsNothing);
    await tester.tap(find.byKey(const ValueKey('tab-settings')));
    await tester.pumpAndSettle();
    await hold(tester, todayTab, const Duration(seconds: 3));
    await tester.enterText(find.byKey(pinField), '123456');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(desk.invitations, 0);
    expect(find.text('4444 3333 2222 1111'), findsOneWidget);
  });

  testWidgets('a recipient can still choose to enter an invite code', (tester) async {
    phone(tester);
    final desk = _Desk(DeskStep.welcome);
    await tester.pumpWidget(app(desk, []));
    await tester.pumpAndSettle();
    await hold(tester, title, const Duration(seconds: 3));
    await tester.enterText(find.byKey(pinField), '123456');
    await tester.tap(find.text('I have a code'));
    await tester.pumpAndSettle();
    expect(desk.invitations, 0);
    expect(find.byKey(const ValueKey('pair-join')), findsOneWidget);
  });
}

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:rankwise/margin/keepsakes.dart';
import 'package:rankwise/margin/thread.dart';
import 'package:rankwise/sync/signals.dart';
import 'package:rankwise/ui/margin/keepsakes_view.dart';
import 'package:rankwise/ui/margin/thread_view.dart';
import 'package:rankwise/ui/theme.dart';

import 'support/ui_harness.dart';

void main() {
  setUpAll(loadAppFonts);

  testWidgets('the box: pulse, lamp, highlight from the menu, countdown, a sealed note; nothing shows a forbidden word', (tester) async {
    await loadGrain(tester);
    tester.view.physicalSize = const Size(900, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final now = DateTime(2026, 12, 15, 18);
    final (a, b) = LoopLink.pair();
    final me = Thread(link: a, clock: () => now, deviceId: 'me');
    final them = Thread(link: b, clock: () => now, deviceId: 'them');
    final ops = <Map<String, Object?>>[];
    final ks = Keepsakes(send: (o) {
      ops.add(o);
      me.queueOp(o);
    }, clock: () => now);
    final theirs = Keepsakes(send: them.queueOp, clock: () => now);
    them.onExtraOp = (op, {required own}) => theirs.receive(op, own: own);
    final lamp = ValueNotifier(Presence.offline);
    final open = ValueNotifier(false);
    me.send('the library steps, first evening');
    await tester.pump();
    await tester.pumpWidget(MaterialApp(
      builder: (c, w) => RwScope(night: false, child: w!),
      home: KeepsakesLayer(
        keepsakes: ks,
        thread: me,
        open: open,
        clock: () => now,
        changeDecoy: (r, d) async => r == '246810',
        child: ThreadView(
          thread: me,
          name: 'Doubt notes',
          clock: () => now,
          headerExtras: KeepsakeCues(keepsakes: ks, presence: lamp, onOpen: () => open.value = true),
          lineActions: (l) => keepsakeActions(ks, l),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    // The lamp lights without a word.
    expect(find.byKey(const ValueKey('lamp-offline')), findsOneWidget);
    lamp.value = Presence.inChat;
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('lamp-inChat')), findsOneWidget);
    expect(find.text('online'), findsNothing);

    // The flame sends one pulse; theirs glows on arrival.
    await tester.tap(find.byKey(const ValueKey('pulse')));
    await tester.pumpAndSettle();
    expect(theirs.pulsesWaiting, 1);
    ks.receive({'o': 'pu', 'at': now.millisecondsSinceEpoch}, own: false);
    await tester.pump();
    expect(find.byKey(const ValueKey('pulse-count')), findsOneWidget);
    await tester.pumpAndSettle();

    // Highlight from the line's menu.
    await tester.longPress(find.text('the library steps, first evening'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('menu-highlight')));
    await tester.pumpAndSettle();
    expect(theirs.highlights, hasLength(1));

    // The box: the moment is there.
    await tester.tap(find.byKey(const ValueKey('keepsakes')));
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('moment-${me.lines.first.id}')), findsOneWidget);

    // Countdown.
    await tester.tap(find.byKey(const ValueKey('ks-countdown')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('day-plus')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('countdown-save')));
    await tester.pumpAndSettle();
    expect(theirs.countdown!.daysLeft(now), 8);
    expect(find.byKey(const ValueKey('countdown-chip')), findsOneWidget);

    // A note sealed for 7 days: they see the title only.
    await tester.tap(find.byKey(const ValueKey('ks-letters')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('letter-new')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('letter-title')), 'Open when the mock is over');
    await tester.enterText(find.byKey(const ValueKey('letter-body')), 'Proud of you.');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('letter-seal')));
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.text('Open when the mock is over'), findsOneWidget);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump();
    final l = theirs.letters.single;
    expect(l.title, 'Open when the mock is over');
    expect(l.text, isNull);

    // Decoy PIN tab rejects a wrong PIN.
    await tester.tap(find.byKey(const ValueKey('ks-pins')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('decoy-current')), '000000');
    await tester.enterText(find.byKey(const ValueKey('decoy-new')), '135799');
    await tester.tap(find.byKey(const ValueKey('decoy-save')));
    await tester.pumpAndSettle();
    expect(find.text('That isn\'t your PIN.'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('ks-close')));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    me.dispose();
    them.dispose();
    ks.dispose();
    theirs.dispose();
  });
}

import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/margin/thread.dart';
import 'package:rankwise/ui/margin/thread_view.dart';
import 'package:rankwise/ui/theme.dart';

import 'thread_test.dart' show Pair;

void main() {
  testWidgets('a scheduled line waits, then goes out once at its time (11.27)', (tester) async {
    final p = Pair();
    p.me.schedule('good luck for the mock', p.now.add(const Duration(hours: 1)));
    await tester.pump();
    expect(p.me.scheduled, hasLength(1));
    expect(p.them.lines, isEmpty, reason: 'the other person sees nothing until it is sent');
    expect(p.me.sendDue(), 0);
    p.now = p.now.add(const Duration(minutes: 61));
    expect(p.me.sendDue(), 1);
    await tester.pump();
    expect(p.them.lines.single.text, 'good luck for the mock');
    expect(p.me.scheduled, isEmpty);
    expect(p.me.sendDue(), 0);
    p.dispose();
  });

  testWidgets('a schedule made on one of my devices is sent by another; a double send shows once', (tester) async {
    // Two of my devices (mine1, mine2) and the other person, all on one relay: mine2 mirrors mine1's ops as own.
    final p = Pair();
    final (l2, _) = LoopLink.pair();
    final mine2 = Thread(link: l2, clock: () => p.now, deviceId: 'me2');
    p.me.schedule('tonight', p.now.add(const Duration(hours: 2)));
    await tester.pump();
    final ops = [
      {'o': 'sc', 'id': p.me.scheduled.single.id, 'x': 'tonight', 'at': p.me.scheduled.single.at.millisecondsSinceEpoch, 'u': 'op1'}
    ];
    mine2.receiveOwn(ops);
    expect(mine2.scheduled.single.text, 'tonight');
    p.now = p.now.add(const Duration(hours: 3));
    mine2.sendDue();
    final sent = mine2.lines.single;
    // mine2's line reaches mine1 as its own and the other person as theirs; mine1 then also wakes up.
    p.me.receiveOwn([
      {'o': 't', 'id': sent.id, 'at': sent.at.millisecondsSinceEpoch, 'x': sent.text, 'u': 'op2'}
    ]);
    expect(p.me.scheduled, isEmpty);
    expect(p.me.sendDue(), 0);
    expect(p.me.lines.where((l) => l.text == 'tonight'), hasLength(1));
    mine2.dispose();
    p.dispose();
  });

  testWidgets('long-press the stamp: Send later, then the Scheduled bar sends now or deletes', (tester) async {
    tester.view.physicalSize = const Size(900, 700) * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final p = Pair();
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: (context, c) => RwScope(night: false, child: c!),
      home: ThreadView(thread: p.me, name: 'Doubt notes', clock: () => p.now),
    ));
    await tester.pump();
    await tester.enterText(find.byType(EditableText), 'see you at 8');
    await tester.pump();
    await tester.longPress(find.byKey(const ValueKey('send')));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(const ValueKey('later-0')));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(p.me.scheduled.single.text, 'see you at 8');
    expect(p.me.scheduled.single.at, p.now.add(const Duration(hours: 1)));
    expect(find.text('Scheduled (1)'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('scheduled-toggle')));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(ValueKey('send-now-${p.me.scheduled.single.id}')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(p.me.scheduled, isEmpty);
    await tester.pump();
    expect(p.them.lines.single.text, 'see you at 8');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
    p.dispose();
  });
}

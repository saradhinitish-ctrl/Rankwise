import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/ui/margin/thread_view.dart';
import 'package:rankwise/ui/theme.dart';
import 'package:rankwise/margin/text_shape.dart';
import 'package:rankwise/margin/link_preview.dart';
import 'package:rankwise/margin/thread.dart';

import 'thread_test.dart' show Pair;

void main() {
  testWidgets('pins are shared, at most 3, the oldest goes first, and unpin reaches both (11.19)', (tester) async {
    final p = Pair();
    final ls = [for (var i = 0; i < 4; i++) p.me.send('line $i')];
    await tester.pump();
    p.me.pin(ls[0].id, true);
    p.now = p.now.add(const Duration(seconds: 1));
    p.them.pin(ls[1].id, true);
    await tester.pump();
    expect(p.me.pins, [ls[0].id, ls[1].id]);
    expect(p.them.pins, [ls[0].id, ls[1].id]);
    p.now = p.now.add(const Duration(seconds: 1));
    p.me.pin(ls[2].id, true);
    p.now = p.now.add(const Duration(seconds: 1));
    p.me.pin(ls[3].id, true);
    await tester.pump();
    expect(p.them.pins, [ls[1].id, ls[2].id, ls[3].id]);
    expect(p.me.pinned.first.id, ls[3].id, reason: 'newest pin first');
    p.them.pin(ls[2].id, false);
    await tester.pump();
    expect(p.me.pins, [ls[1].id, ls[3].id]);
    p.me.unsend(ls[3].id);
    await tester.pump();
    expect(p.me.pinned.map((l) => l.id), [ls[1].id], reason: 'a deleted line drops out of the strip');
    final saved = p.me.snapshot();
    final again = Thread(link: LoopLink(), store: MemoryThreadStore()..data = saved);
    await again.restore();
    expect(again.pins, p.me.pins);
    again.dispose();
    p.dispose();
  });

  testWidgets('two people pinning at the same moment get the same strip', (tester) async {
    final p = Pair();
    final x = p.me.send('x'), y = p.me.send('y');
    await tester.pump();
    p.me.pin(x.id, true);
    p.them.pin(y.id, true);
    await tester.pump();
    expect(p.me.pins, p.them.pins);
    p.dispose();
  });

  testWidgets('forward re-sends within the conversation with a Forwarded label and the same media (11.26)', (tester) async {
    final p = Pair();
    p.them.send('their note');
    await tester.pump();
    p.now = p.now.add(const Duration(minutes: 1));
    final f = p.me.forward(p.me.lines.single.id)!;
    await tester.pump();
    expect(f.forwarded, isTrue);
    expect(f.mine, isTrue);
    expect(p.them.lines.last.text, 'their note');
    expect(p.them.lines.last.forwarded, isTrue);
    p.me.addCallNote(video: false, mine: true, how: 'done');
    expect(p.me.forward(p.me.lines.last.id), isNull, reason: 'call notes are not forwarded');
    p.dispose();
  });

  testWidgets('stars are private: the other person never sees them', (tester) async {
    final p = Pair();
    final l = p.me.send('remember this');
    await tester.pump();
    p.me.star(l.id, true);
    await tester.pump();
    expect(p.me.starred.single.id, l.id);
    expect(p.them.lines.single.starred, isFalse);
    p.me.star(l.id, false);
    expect(p.me.starred, isEmpty);
    p.dispose();
  });

  testWidgets('call notes stay on this device, never count as unread and break note groups (11.25)', (tester) async {
    final p = Pair();
    p.them.send('a');
    await tester.pump();
    p.now = p.now.add(const Duration(seconds: 30));
    p.me.addCallNote(video: true, mine: false, how: 'missed');
    p.now = p.now.add(const Duration(seconds: 30));
    p.them.send('b');
    await tester.pump();
    expect(p.them.lines.where((l) => l.isNote), isEmpty);
    expect(p.me.unread().map((l) => l.text), ['a', 'b']);
    final ls = p.me.lines;
    expect(ls[1].isNote, isTrue);
    expect(groupPos(ls, 0), GroupPos.single);
    expect(groupPos(ls, 2), GroupPos.single);
    expect(p.me.canEdit(ls[1]), isFalse);
    p.me.pin(ls[1].id, true);
    expect(p.me.pins, isEmpty);
    p.dispose();
  });

  testWidgets('pin and star from the menu; the pinned strip shows and unpins; a missed session offers to start again', (tester) async {
    tester.view.physicalSize = const Size(900, 700) * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final p = Pair();
    p.them.send('meet at six');
    await tester.pump();
    p.now = p.now.add(const Duration(minutes: 1));
    p.me.addCallNote(video: false, mine: false, how: 'missed');
    bool? calledBack;
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: (context, c) => RwScope(night: false, child: c!),
      home: ThreadView(thread: p.me, name: 'Doubt notes', clock: () => p.now, onCall: (v) => calledBack = v),
    ));
    await tester.pump();
    expect(find.text('Missed voice session'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('call-back')));
    expect(calledBack, isFalse);

    await tester.longPress(find.textContaining('meet at six', findRichText: true));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(const ValueKey('menu-pin')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('pin-strip')), findsOneWidget);
    await tester.pump();
    expect(p.them.pins, hasLength(1));

    await tester.longPress(find.textContaining('meet at six', findRichText: true).first);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(const ValueKey('menu-star')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('starred')), findsOneWidget);

    p.now = p.now.add(const Duration(minutes: 1));
    p.me.send('my own words');
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.longPress(find.textContaining('my own words', findRichText: true).first);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(const ValueKey('menu-info')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('info-card')), findsOneWidget);
    expect(find.byKey(const ValueKey('info-Delivered')), findsOneWidget);
    await tester.tapAt(const Offset(30, 300));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('info-card')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('unpin')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('pin-strip')), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
    p.dispose();
  });

  test('firstLink finds the first web address', () {
    expect(firstLink('see https://example.com/a?b=1, ok'), 'https://example.com/a?b=1');
    expect(firstLink('www.ncert.nic.in.'), 'https://www.ncert.nic.in');
    expect(firstLink('no link here'), isNull);
  });

  testWidgets('a link preview is made while typing, can be removed, and travels inside the line (11.17)', (tester) async {
    tester.view.physicalSize = const Size(900, 700) * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final p = Pair();
    final asked = <String>[];
    Future<LinkPreview?> fetch(String u) async {
      asked.add(u);
      return LinkPreview(url: u, title: 'Electrostatics notes', site: 'example.com', desc: 'Coulomb, fields and potential.');
    }

    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: (context, c) => RwScope(night: false, child: c!),
      home: ThreadView(thread: p.me, name: 'Doubt notes', clock: () => p.now, linkPreviews: fetch),
    ));
    await tester.pump();
    await tester.enterText(find.byType(EditableText), 'read https://example.com/es');
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 300));
    expect(asked, ['https://example.com/es']);
    expect(find.byKey(const ValueKey('draft-preview')), findsOneWidget);
    expect(find.text('Electrostatics notes'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(p.them.lines.single.preview?.title, 'Electrostatics notes');
    expect(find.text('Electrostatics notes'), findsOneWidget, reason: 'now in the sent note, gone from the composer');

    await tester.enterText(find.byType(EditableText), 'and https://example.com/x');
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const ValueKey('drop-preview')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('draft-preview')), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
    p.dispose();
  });
}

import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/margin/thread.dart';
import 'package:rankwise/margin/words.g.dart';
import 'package:rankwise/ui/margin/thread_view.dart';
import 'package:rankwise/ui/theme.dart';
import 'package:rankwise/ui/widgets/bubble.dart';

class Duo {
  Duo() {
    final (a, b) = LoopLink.pair();
    la = a;
    me = Thread(link: a, clock: () => now, deviceId: 'me');
    them = Thread(link: b, clock: () => now, deviceId: 'them');
  }
  DateTime now = DateTime(2026, 12, 13, 21);
  late LoopLink la;
  late Thread me, them;
  final typing = ValueNotifier(false);
  final subtitle = ValueNotifier('online');
  var locked = false;

  Widget app({bool night = false}) => MaterialApp(
        debugShowCheckedModeBanner: false,
        builder: (context, c) => RwScope(night: night, child: c!),
        home: ThreadView(thread: me, name: 'Doubt notes', subtitle: subtitle, theirTyping: typing, clock: () => now, onLock: () => locked = true),
      );
}

Future<void> mount(WidgetTester tester, Duo d, {Size size = const Size(900, 700)}) async {
  tester.view.physicalSize = size * 2;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(d.app());
  await tester.pump();
}

Future<void> finish(WidgetTester tester, Duo d) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 6));
  d.me.dispose();
  d.them.dispose();
}

Future<void> type(WidgetTester tester, String text) async {
  await tester.enterText(find.byKey(const ValueKey('composer')), text);
  await tester.pump();
}

Future<void> press(WidgetTester tester, LogicalKeyboardKey key, {bool shift = false, bool meta = false}) async {
  if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  if (meta) await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
  await tester.sendKeyEvent(key);
  if (meta) await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
  if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  await tester.pump();
}

ScrollController listController(WidgetTester tester) => tester.widget<ListView>(find.byKey(const ValueKey('thread-list'))).controller!;

void main() {
  testWidgets('Return sends, Shift+Return inserts a newline; the bubble appears at once and ticks advance', (tester) async {
    final d = Duo();
    await mount(tester, d);
    await tester.tap(find.byKey(const ValueKey('composer')));
    await type(tester, 'line one');
    await press(tester, LogicalKeyboardKey.enter, shift: true);
    expect(find.text('line one\n'), findsOneWidget, reason: 'newline, not sent');
    expect(d.me.lines, isEmpty);
    await tester.enterText(find.byKey(const ValueKey('composer')), 'line one\nline two');
    await press(tester, LogicalKeyboardKey.enter);
    expect(d.me.lines.single.text, 'line one\nline two');
    expect(find.textContaining('line two', findRichText: true), findsOneWidget);
    await tester.pump();
    await tester.pump();
    expect(d.me.lines.single.state, LineState.delivered);
    expect(find.byWidgetPredicate((w) => w is Ticks && w.state == TickState.delivered), findsOneWidget);
    expect(d.them.lines.single.text, 'line one\nline two');
    await finish(tester, d);
  });

  testWidgets('reply from the menu shows the bar, sends a quote, and the quote scrolls to the original', (tester) async {
    final d = Duo();
    for (var i = 0; i < 40; i++) {
      d.them.send('their line $i');
      d.now = d.now.add(const Duration(minutes: 1));
    }
    await tester.pump();
    // Everything already read, so the list opens at the bottom.
    final last = d.me.lines.last;
    d.me.seen(last.id);
    await mount(tester, d);
    await tester.longPress(find.textContaining('their line 39', findRichText: true));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const ValueKey('menu-reply')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('reply-bar')), findsOneWidget);
    await type(tester, 'yes!');
    await press(tester, LogicalKeyboardKey.enter);
    await tester.pump(const Duration(milliseconds: 400));
    final mine = d.me.lines.last;
    expect(mine.replyTo, last.id);
    expect(find.byKey(const ValueKey('reply-bar')), findsNothing);
    expect(find.byKey(ValueKey('quote-${last.id}')), findsOneWidget);
    await finish(tester, d);
  });

  testWidgets('double tap leaves the quick reaction (👍); the menu reaction replaces it', (tester) async {
    final d = Duo();
    d.them.send('look at this');
    await tester.pump();
    await mount(tester, d);
    final id = d.me.lines.single.id;
    await tester.tap(find.textContaining('look at this', findRichText: true));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.textContaining('look at this', findRichText: true));
    await tester.pump(const Duration(milliseconds: 500));
    expect(d.me.byId(id)!.myReaction, '👍');
    expect(find.byKey(ValueKey('reactions-$id')), findsOneWidget);
    await tester.longPress(find.textContaining('look at this', findRichText: true));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const ValueKey('react-😂')));
    await tester.pump(const Duration(milliseconds: 500));
    expect(d.me.byId(id)!.myReaction, '😂');
    expect(d.them.lines.single.theirReaction, '😂');
    await finish(tester, d);
  });

  testWidgets('↑ in an empty composer edits the last line; Esc cancels; Return saves the edit', (tester) async {
    final d = Duo();
    await mount(tester, d);
    await tester.tap(find.byKey(const ValueKey('composer')));
    await type(tester, 'helo');
    await press(tester, LogicalKeyboardKey.enter);
    await tester.pump();
    await press(tester, LogicalKeyboardKey.arrowUp);
    expect(find.text('Editing'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.escape);
    expect(find.text('Editing'), findsNothing);
    await press(tester, LogicalKeyboardKey.arrowUp);
    await tester.enterText(find.byKey(const ValueKey('composer')), 'hello');
    await press(tester, LogicalKeyboardKey.enter);
    await tester.pump();
    expect(d.me.lines.single.text, 'hello');
    expect(d.me.lines, hasLength(1));
    expect(find.text('edited '), findsOneWidget);
    expect(d.them.lines.single.text, 'hello');
    await finish(tester, d);
  });

  testWidgets('delete for me has a 5 s undo; delete for everyone folds the note away and leaves no trace on either side', (tester) async {
    final d = Duo();
    d.me.send('keep me');
    d.me.send('remove me');
    await tester.pump();
    await mount(tester, d);
    await tester.longPress(find.textContaining('keep me', findRichText: true));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const ValueKey('menu-delete-me')));
    await tester.pump();
    expect(find.textContaining('keep me', findRichText: true), findsNothing);
    await tester.tap(find.byKey(const ValueKey('undo')));
    await tester.pump();
    expect(find.textContaining('keep me', findRichText: true), findsOneWidget);
    await tester.longPress(find.textContaining('remove me', findRichText: true));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const ValueKey('menu-delete-all')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 170));
    expect(find.textContaining('remove me', findRichText: true), findsOneWidget, reason: 'still folding away');
    await tester.pump(ThreadViewState.eraseTime);
    await tester.pump();
    expect(find.textContaining('remove me', findRichText: true), findsNothing);
    expect(find.text(W.gone), findsNothing);
    expect(d.them.lines.map((l) => l.text), ['keep me']);
    expect(d.me.lines.map((l) => l.text), ['keep me']);
    await finish(tester, d);
  });

  testWidgets('opens at the unread divider with 30 unread, at the bottom with none', (tester) async {
    final d = Duo();
    for (var i = 0; i < 30; i++) {
      d.me.send('mine $i');
      d.now = d.now.add(const Duration(seconds: 20));
    }
    for (var i = 0; i < 30; i++) {
      d.them.send('new $i');
      d.now = d.now.add(const Duration(seconds: 20));
    }
    await tester.pump();
    await mount(tester, d);
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('unread-divider')), findsOneWidget);
    expect(find.text('30 ${W.unreadMany}'), findsOneWidget);
    expect(listController(tester).offset, greaterThan(100), reason: 'scrolled up to the divider, not at the bottom');
    await finish(tester, d);

    final e = Duo();
    for (var i = 0; i < 30; i++) {
      e.me.send('mine $i');
    }
    await tester.pump();
    await mount(tester, e);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('unread-divider')), findsNothing);
    expect(listController(tester).offset, 0);
    await finish(tester, e);
  });

  testWidgets('arrivals while scrolled up never move the list and count on the jump button', (tester) async {
    final d = Duo();
    for (var i = 0; i < 60; i++) {
      d.me.send('history $i');
    }
    await tester.pump();
    await mount(tester, d);
    final c = listController(tester);
    c.jumpTo(1500);
    await tester.pump();
    final onScreen = find.textContaining('history ', findRichText: true).evaluate().map((e) => (e.widget as RichText).text.toPlainText()).firstWhere((t) {
      final y = tester.getTopLeft(find.textContaining(t.split('\n').first, findRichText: true).first).dy;
      return y > 100 && y < 500;
    });
    final anchor = find.textContaining(onScreen.split('\n').first, findRichText: true).first;
    final y = tester.getTopLeft(anchor).dy;
    expect(find.byKey(const ValueKey('jump-latest')), findsOneWidget);
    d.them.send('one');
    d.them.send('two');
    await tester.pump();
    await tester.pump();
    expect(tester.getTopLeft(anchor).dy, y, reason: 'what is on screen stays put');
    expect(find.descendant(of: find.byKey(const ValueKey('jump-count')), matching: find.text('2')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('jump-latest')));
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 25));
    }
    expect(c.offset, 0);
    await finish(tester, d);
  });

  testWidgets('⌘F searches with a count; Esc closes it; ⌘L locks', (tester) async {
    final d = Duo();
    d.them.send('Kirchhoff loops');
    d.me.send('kirchhoff again');
    d.them.send('nothing here');
    await tester.pump();
    await mount(tester, d);
    await press(tester, LogicalKeyboardKey.keyF, meta: true);
    expect(find.byKey(const ValueKey('search-field')), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('search-field')), 'kirch');
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('1 of 2'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.escape);
    expect(find.byKey(const ValueKey('search-field')), findsNothing);
    await press(tester, LogicalKeyboardKey.keyL, meta: true);
    expect(d.locked, isTrue);
    await finish(tester, d);
  });

  testWidgets('typing shows in the header and as a footer bubble without moving the list', (tester) async {
    final d = Duo();
    d.them.send('hey');
    await tester.pump();
    await mount(tester, d);
    final c = listController(tester);
    final y = tester.getTopLeft(find.textContaining('hey', findRichText: true)).dy;
    d.typing.value = true;
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('typing…'), findsOneWidget);
    expect(tester.getTopLeft(find.textContaining('hey', findRichText: true)).dy, y);
    expect(c.offset, 0);
    d.typing.value = false;
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('online'), findsOneWidget);
    await finish(tester, d);
  });

  testWidgets('swipe right past 56 pt starts a reply; a short swipe does not', (tester) async {
    final d = Duo();
    d.them.send('swipe me');
    await tester.pump();
    await mount(tester, d);
    final f = find.textContaining('swipe me', findRichText: true);
    await tester.drag(f, const Offset(60, 0));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('reply-bar')), findsNothing);
    await tester.drag(f, const Offset(140, 0));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('reply-bar')), findsOneWidget);
    await finish(tester, d);
  });

  testWidgets('lines seen for 500 ms are marked read', (tester) async {
    final d = Duo();
    final l = d.them.send('read me');
    await tester.pump();
    await mount(tester, d);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 1100));
    await tester.pump();
    expect(l.state, LineState.read);
    await finish(tester, d);
  });

  testWidgets('": hea" offers emoji; picking one replaces the code', (tester) async {
    final d = Duo();
    await mount(tester, d);
    await tester.tap(find.byKey(const ValueKey('composer')));
    await type(tester, 'love :hea');
    expect(find.byKey(const ValueKey('emoji-heart')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('emoji-heart')));
    await tester.pump();
    expect(tester.widget<EditableText>(find.byType(EditableText)).controller.text, 'love ❤️');
    await finish(tester, d);
  });

  testWidgets('the unread divider fades away 2 s after you reach the bottom', (tester) async {
    final d = Duo();
    for (var i = 0; i < 3; i++) {
      d.them.send('new $i');
      d.now = d.now.add(const Duration(seconds: 20));
    }
    await tester.pump();
    await mount(tester, d);
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const ValueKey('unread-divider')), findsOneWidget, reason: 'still there before 2 s');
    await tester.pump(const Duration(milliseconds: 1100));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const ValueKey('unread-divider')), findsNothing);
    await finish(tester, d);
  });

  testWidgets('the date floats at the top while scrolling and fades 1.2 s after it stops', (tester) async {
    final d = Duo();
    d.now = DateTime(2026, 12, 1, 9);
    for (var i = 0; i < 60; i++) {
      d.me.send('history $i');
      d.now = d.now.add(const Duration(hours: 5));
    }
    await tester.pump();
    await mount(tester, d);
    Finder chip() => find.byKey(const ValueKey('floating-date'));
    listController(tester).jumpTo(1200);
    await tester.pump();
    expect(chip(), findsOneWidget);
    double opacity() => tester.widget<AnimatedOpacity>(find.ancestor(of: chip(), matching: find.byType(AnimatedOpacity)).first).opacity;
    expect(opacity(), 1);
    await tester.pump(const Duration(milliseconds: 1300));
    expect(opacity(), 0);
    await finish(tester, d);
  });

  testWidgets('a removed reaction shrinks away instead of vanishing', (tester) async {
    final d = Duo();
    d.them.send('react to me');
    await tester.pump();
    await mount(tester, d);
    final id = d.me.lines.single.id;
    d.me.react(id, '😮');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    Finder sticker() => find.descendant(of: find.byKey(ValueKey('reactions-$id')), matching: find.text('😮'));
    expect(sticker(), findsWidgets);
    d.me.react(id, '😮'); // the same one again takes it off
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(sticker(), findsWidgets, reason: 'shrinking, not gone yet');
    await tester.pump(const Duration(milliseconds: 200));
    expect(sticker(), findsNothing);
    await finish(tester, d);
  });

  testWidgets('ticks write themselves on and settle when a line goes out', (tester) async {
    final d = Duo();
    d.la.delay = const Duration(milliseconds: 600);
    await mount(tester, d);
    await type(tester, 'tick tock');
    await press(tester, LogicalKeyboardKey.enter);
    await tester.pump(const Duration(milliseconds: 200));
    TickState tick() => tester.widget<Ticks>(find.byType(Ticks)).state;
    expect(tick(), TickState.pending);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 400));
    expect(tick(), isNot(TickState.pending));
    await finish(tester, d);
  });

  testWidgets('an edit crossfades the words instead of swapping them', (tester) async {
    final d = Duo();
    await mount(tester, d);
    d.me.send('frist try');
    await tester.pump(const Duration(milliseconds: 600));
    d.me.edit(d.me.lines.single.id, 'first try');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 70));
    expect(find.textContaining('frist try', findRichText: true), findsOneWidget, reason: 'old words still fading out');
    expect(find.textContaining('first try', findRichText: true), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('frist try', findRichText: true), findsNothing);
    await finish(tester, d);
  });
}

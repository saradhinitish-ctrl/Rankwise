import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:rankwise/margin/thread.dart';
import 'package:rankwise/ui/margin/desk_art.dart';
import 'package:rankwise/ui/margin/looks.dart';
import 'package:rankwise/ui/margin/thread_view.dart';
import 'package:rankwise/ui/theme.dart';
import 'dart:io';

import 'support/ui_harness.dart';

/// The five looks (and the paper desk), each on a phone and in the Mac quarter panel and window.
/// Regenerate deliberately with --update-goldens.
void main() {
  setUpAll(loadAppFonts);
  setUp(() => Looks.clock = () => DateTime(2026, 12, 13, 20, 24));
  tearDown(() => Looks.clock = DateTime.now);

  /// A believable evening: two days, groups, a reply, reactions, formatting, a big emoji, one unsent, every tick state.
  Future<(Thread, Thread)> conversation(WidgetTester tester) async {
    final (la, lb) = LoopLink.pair();
    var t = DateTime(2026, 12, 12, 22, 40);
    final me = Thread(link: la, clock: () => t, deviceId: 'me');
    final them = Thread(link: lb, clock: () => t, deviceId: 'them');
    Future<void> at(int dayOffset, int h, int m) async {
      t = DateTime(2026, 12, 12 + dayOffset, h, m);
      await tester.pump();
    }

    await at(0, 22, 40);
    them.send('did you finish the *rotational motion* set?');
    await at(0, 22, 41);
    me.send('almost, stuck on the rolling disc one');
    await at(0, 22, 41);
    me.send('the one where it rolls without slipping 😭');
    await at(0, 22, 44);
    them.send('use _energy_, not torque. KE = ½Iω² + ½mv²');
    await at(0, 22, 46);
    me.send('ohhh that works');
    await at(0, 22, 46);
    them.react(them.lines.last.id, '😂');
    await at(1, 20, 2);
    them.send('good morning nerd ☀️');
    await at(1, 20, 3);
    them.send('mock 2 tonight? www.nta.ac.in has the new pattern');
    final ask = them.lines.last;
    await at(1, 20, 15);
    me.send('yes!! after dinner', replyTo: me.byId(ask.id)!.id);
    await at(1, 20, 15);
    me.send('🥳');
    await at(1, 20, 18);
    them.send('wrong chat lol');
    await at(1, 20, 18);
    them.unsend(them.lines.last.id);
    await at(1, 20, 21);
    me.send('`v = ωr` is all you need');
    await at(1, 20, 21);
    final seenUpTo = me.lines.where((l) => !l.mine).last.id;
    me.seen(seenUpTo);
    them.seen(them.lines.where((l) => !l.mine).toList()[them.lines.where((l) => !l.mine).length - 2].id);
    await tester.pump(const Duration(seconds: 2));
    la.peerUp = false;
    await at(1, 20, 23);
    me.send('ok see you at 9');
    await tester.pump();
    la.up = false;
    me.online = false;
    me.send('bring snacks');
    await tester.pump();
    return (me, them);
  }


  Widget app(Thread me, int look, {bool night = false}) => MaterialApp(
        debugShowCheckedModeBanner: false,
        builder: (context, c) => RwScope(night: night, child: LookScope(look: look, child: c!)),
        home: ThreadView(thread: me, name: 'Doubt notes', subtitle: ValueNotifier('online'), theirTyping: ValueNotifier(true), clock: () => DateTime(2026, 12, 13, 20, 24)),
      );

  const sizes = {'phone': Size(412, 915), 'panel': Size(380, 900), 'mac': Size(1280, 800)};
  for (final look in Looks.all.skip(1)) {
    for (final e in sizes.entries) {
      final name = 'look_${look.title.toLowerCase().replaceAll(' ', '_')}_${e.key}';
      testWidgets(name, (tester) async {
        final (me, them) = await conversation(tester);
        tester.view.physicalSize = e.value * 2;
        tester.view.devicePixelRatio = 2;
        addTearDown(tester.view.reset);
        await loadGrain(tester);
        await tester.pumpWidget(SizedBox.expand(key: const ValueKey('shot'), child: app(me, look.id)));
        // Past the opening fade, at a fixed moment of the scene.
        await tester.pump(const Duration(seconds: 2));
        await tester.pump(const Duration(milliseconds: 500));
        expect(tester.takeException(), isNull);
        expect(find.byKey(const ValueKey('looks')), findsOneWidget);
        await expectLater(find.byKey(const ValueKey('shot')), matchesGoldenFile('goldens/$name.png'));
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(minutes: 1));
        me.dispose();
        them.dispose();
      });
    }
  }

  testWidgets('look_chooser', (tester) async {
    final (me, them) = await conversation(tester);
    tester.view.physicalSize = const Size(412, 915) * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await loadGrain(tester);
    LookChoice.current.value = 1;
    addTearDown(() => LookChoice.current.value = 0);
    await tester.pumpWidget(SizedBox.expand(
      key: const ValueKey('shot'),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        builder: (context, c) => RwScope(night: true, child: LookHost(child: c!)),
        home: ThreadView(thread: me, name: 'Doubt notes', subtitle: ValueNotifier('online'), clock: () => DateTime(2026, 12, 13, 20, 24)),
      ),
    ));
    await tester.pump(const Duration(seconds: 2));
    await tester.tap(find.byKey(const ValueKey('looks')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const ValueKey('look-1')), findsOneWidget);
    await expectLater(find.byKey(const ValueKey('shot')), matchesGoldenFile('goldens/look_chooser.png'));
    // Choosing a look switches the whole area and closes the chooser.
    await tester.tap(find.byKey(const ValueKey('look-4')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 100));
    expect(LookChoice.current.value, 4);
    expect(find.byKey(const ValueKey('look-4')), findsNothing);
    final ctx = tester.element(find.byType(ThreadView));
    expect(DeskPalette.of(ctx).look, 4);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 1));
    me.dispose();
    them.dispose();
  });

  test('the chosen look is kept per device', () async {
    final dir = await Directory.systemTemp.createTemp('look');
    await LookChoice.load(dir);
    await LookChoice.set(4);
    LookChoice.current.value = 0;
    await LookChoice.load(dir);
    expect(LookChoice.current.value, 4);
    LookChoice.current.value = 0;
    await dir.delete(recursive: true);
  });

  test('a retired look falls back to the paper desk', () async {
    final dir = await Directory.systemTemp.createTemp('look');
    for (final gone in [2, 3, 9]) {
      await File('${dir.path}/look').writeAsString('$gone');
      LookChoice.current.value = 1;
      await LookChoice.load(dir);
      expect(LookChoice.current.value, 0);
      expect(Looks.paletteFor(gone), isNull);
    }
    await dir.delete(recursive: true);
  });

  testWidgets('Increase Contrast keeps the plain paper desk', (tester) async {
    late DeskPalette seen;
    await tester.pumpWidget(RwScope(
      night: true,
      access: const RwAccess(increaseContrast: true),
      child: LookScope(look: 1, child: Builder(builder: (c) {
        seen = DeskPalette.of(c);
        return const SizedBox();
      })),
    ));
    expect(seen.paper, isTrue);
  });
}

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:rankwise/margin/media.dart';
import 'package:rankwise/margin/media_kit.dart';
import 'package:rankwise/margin/voice.dart';
import 'package:rankwise/ui/margin/doodle_pad.dart';
import 'package:rankwise/ui/margin/media_view.dart';
import 'package:rankwise/ui/margin/shared_desk_view.dart';
import 'package:rankwise/ui/margin/thread_view.dart';
import 'package:rankwise/ui/theme.dart';

import 'shared_desk_test.dart' show DeskPair;

class _Player implements VoicePlayer {
  @override
  Stream<VoiceEvent> get events => const Stream.empty();
  @override
  Future<void> play(Uint8List bytes, {int fromMs = 0, double speed = 1}) async {}
  @override
  Future<void> pause() async {}
  @override
  Future<void> resume() async {}
  @override
  Future<void> seek(int ms) async {}
  @override
  Future<void> setSpeed(double speed) async {}
  @override
  Future<void> stop() async {}
}

Future<void> size(WidgetTester tester, [Size s = const Size(900, 900)]) async {
  tester.view.physicalSize = s * 2;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
}

Widget host(Widget child) => MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: (context, c) => RwScope(night: false, child: c!),
      home: child,
    );

Future<void> scribble(WidgetTester tester) async {
  final box = tester.getRect(find.byKey(const ValueKey('doodle-canvas')));
  final g = await tester.startGesture(box.topLeft + const Offset(40, 40));
  for (var i = 1; i <= 10; i++) {
    await g.moveBy(const Offset(20, 12));
  }
  await g.up();
  await tester.pump();
}

void main() {
  testWidgets('doodle: draw on the sheet from the composer and it arrives on the other side as a picture', (tester) async {
    await size(tester);
    final p = DeskPair();
    final dir = (await tester.runAsync(() => Directory.systemTemp.createTemp('doodle')))!;
    final s = MediaStore(dir: dir);
    final kit = MediaKit(store: s, thread: p.me, deck: VoiceDeck(player: _Player(), store: s, thread: p.me));
    await tester.pumpWidget(host(MediaScope(kit: kit, child: ThreadView(thread: p.me, name: 'Doubt notes', clock: () => p.now, onLock: () {}))));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('doodle')));
    await tester.pumpAndSettle();
    expect(find.byType(DoodleSheet), findsOneWidget);
    await scribble(tester);
    await tester.tap(find.byKey(const ValueKey('ink-1')));
    await scribble(tester);
    await tester.tap(find.byKey(const ValueKey('doodle-undo')));
    await tester.pump();
    final st = tester.state<DoodleSheetState>(find.byType(DoodleSheet));
    expect(st.strokes, hasLength(1));
    await tester.tap(find.byKey(const ValueKey('doodle-send')));
    for (var i = 0; i < 20 && p.them.lines.isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.byType(DoodleSheet), findsNothing);
    expect(p.me.lines.single.att.single.kind, AttKind.photo);
    expect(p.them.lines.single.att.single.kind, AttKind.photo);
    expect(p.them.lines.single.att.single.w, p.them.lines.single.att.single.h, reason: 'a square sheet');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
    await tester.runAsync(() => dir.delete(recursive: true));
    p.dispose();
  });

  testWidgets('the desk opens from the header; rough work strokes reach the other side', (tester) async {
    await size(tester);
    final p = DeskPair();
    await tester.pumpWidget(host(Builder(
      builder: (context) => ThreadView(thread: p.me, name: 'Doubt notes', clock: () => p.now, onLock: () {}, onDesk: () => showSharedDesk(context, p.myDesk)),
    )));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('desk')));
    await tester.pumpAndSettle();
    expect(find.byType(SharedDeskSheet), findsOneWidget);
    await scribble(tester);
    await tester.pump();
    expect(p.myDesk.strokes, hasLength(1));
    expect(p.theirDesk.strokes, hasLength(1));
    // Theirs writes itself on.
    p.tick();
    p.theirDesk.addStroke([for (var i = 0; i < 30; i++) Offset(i / 30, 0.8)]);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    expect(p.myDesk.strokes, hasLength(2));
    await tester.tap(find.byKey(const ValueKey('doodle-clear')));
    await tester.pump();
    expect(find.bySemanticsLabel('Tap again to clear'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('doodle-clear')));
    await tester.pump();
    expect(p.theirDesk.strokes, isEmpty);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
    p.dispose();
  });

  testWidgets('targets: add, tick off with the pencil strike, and the other side sees it', (tester) async {
    await size(tester);
    final p = DeskPair();
    await tester.pumpWidget(host(SharedDeskSheet(desk: p.myDesk, tab: 2)));
    await tester.pump();
    expect(find.text('the jar is empty'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('add-a')), 'Night walk after results');
    await tester.tap(find.byKey(const ValueKey('add-go')));
    await tester.pumpAndSettle();
    expect(p.theirDesk.targets.single.v['t'], 'Night walk after results');
    expect(find.text('0 of 1 done'), findsOneWidget);
    await tester.tap(find.byKey(ValueKey('tick-${p.myDesk.targets.single.id}')));
    await tester.pumpAndSettle();
    expect(find.text('1 of 1 done'), findsOneWidget);
    expect(p.theirDesk.targets.single.v['d'], isTrue);
    await tester.pumpWidget(const SizedBox());
    p.dispose();
  });

  testWidgets('study music: add a track with a link; it shows on both sides and can be removed', (tester) async {
    await size(tester);
    final p = DeskPair();
    await tester.pumpWidget(host(SharedDeskSheet(desk: p.myDesk, tab: 1)));
    await tester.pump();
    await tester.enterText(find.byKey(const ValueKey('add-a')), 'Deep focus');
    await tester.enterText(find.byKey(const ValueKey('add-b')), 'https://example.com/focus');
    await tester.tap(find.byKey(const ValueKey('add-go')));
    await tester.pumpAndSettle();
    expect(find.text('Deep focus'), findsOneWidget);
    expect(find.text('example.com'), findsOneWidget);
    expect(p.theirDesk.tracks.single.v['l'], 'https://example.com/focus');
    await tester.tap(find.byKey(ValueKey('drop-${p.myDesk.tracks.single.id}')));
    await tester.pumpAndSettle();
    expect(p.theirDesk.tracks, isEmpty);
    expect(find.text('nothing here yet. add the first track'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    unawaited(Future<void>.value());
    p.dispose();
  });
}

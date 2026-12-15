import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/margin/media.dart';
import 'package:rankwise/margin/media_kit.dart';
import 'package:rankwise/margin/thread.dart';
import 'package:rankwise/margin/voice.dart';
import 'package:rankwise/ui/margin/media_view.dart';
import 'package:rankwise/ui/margin/thread_view.dart';
import 'package:rankwise/ui/theme.dart';

import 'media_test.dart' show FakePlayer;

class FakeRecorder implements VoiceRecorder {
  final _levels = StreamController<double>.broadcast();
  int starts = 0, stops = 0, cancels = 0;
  @override
  Stream<double> get levels => _levels.stream;
  @override
  Future<bool> permitted() async => true;
  @override
  Future<void> start() async => starts++;
  @override
  Future<void> pause() async {}
  @override
  Future<void> resume() async {}
  @override
  Future<Uint8List?> stop() async {
    stops++;
    return Uint8List.fromList(List.filled(64, 7));
  }

  @override
  Future<void> cancel() async => cancels++;
}

Future<(Thread, FakeRecorder, MediaKit)> setUpKit(WidgetTester tester) async {
  tester.view.physicalSize = const Size(900, 700) * 2;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  final (a, _) = LoopLink.pair();
  final t = Thread(link: a, deviceId: 'me');
  final dir = await tester.runAsync(() => Directory.systemTemp.createTemp('hold'));
  final store = MediaStore(dir: dir!);
  final rec = FakeRecorder();
  final kit = MediaKit(store: store, thread: t, deck: VoiceDeck(player: FakePlayer(), store: store, thread: t), recorder: rec);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    builder: (context, c) => RwScope(night: false, child: c!),
    home: MediaScope(kit: kit, child: ThreadView(thread: t, name: 'Doubt notes')),
  ));
  await tester.pump();
  return (t, rec, kit);
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> tidy(WidgetTester tester, Thread t) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 6));
  t.dispose();
}

void main() {
  testWidgets('hold the mic to talk, let go to send', (tester) async {
    final (t, rec, _) = await setUpKit(tester);
    final g = await tester.startGesture(tester.getCenter(find.byKey(const ValueKey('mic'))));
    await tester.pump(const Duration(milliseconds: 600)); // long press
    await tester.pump();
    expect(find.byKey(const ValueKey('recorder')), findsOneWidget);
    expect(find.byKey(const ValueKey('rec-slide')), findsOneWidget);
    expect(rec.starts, 1);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 900)));
    await g.moveBy(const Offset(-30, 0));
    await tester.pump();
    await g.up();
    await settle(tester);
    expect(rec.stops, 1);
    expect(find.byKey(const ValueKey('recorder')), findsNothing);
    expect(t.lines.last.att.single.kind, AttKind.voice);
    await tidy(tester, t);
  });

  testWidgets('slide left while holding cancels; slide up locks hands-free', (tester) async {
    final (t, rec, _) = await setUpKit(tester);
    var g = await tester.startGesture(tester.getCenter(find.byKey(const ValueKey('mic'))));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    for (var i = 0; i < 6; i++) {
      await g.moveBy(const Offset(-25, 0));
      await tester.pump();
    }
    await g.up();
    await settle(tester);
    expect(rec.cancels, 1);
    expect(find.byKey(const ValueKey('recorder')), findsNothing);
    expect(t.lines, isEmpty);

    g = await tester.startGesture(tester.getCenter(find.byKey(const ValueKey('mic'))));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    for (var i = 0; i < 4; i++) {
      await g.moveBy(const Offset(0, -25));
      await tester.pump();
    }
    await g.up();
    await tester.pump();
    expect(find.byKey(const ValueKey('recorder')), findsOneWidget, reason: 'locked: still recording after letting go');
    expect(find.byKey(const ValueKey('rec-stop')), findsOneWidget);
    expect(rec.stops, 0);
    await tester.tap(find.byKey(const ValueKey('rec-cancel')));
    await tester.pump();
    await tidy(tester, t);
  });
}

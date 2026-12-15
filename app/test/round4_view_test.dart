import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:rankwise/margin/keepsakes.dart';
import 'package:rankwise/margin/media.dart';
import 'package:rankwise/margin/thread.dart';
import 'package:rankwise/sync/beacon.dart';
import 'package:rankwise/ui/margin/beacon_strip.dart';
import 'package:rankwise/ui/margin/desk_art.dart';
import 'package:rankwise/ui/margin/keepsakes_view.dart';
import 'package:rankwise/ui/theme.dart';
import 'package:rankwise/ui/widgets/date_knock.dart';

import 'support/ui_harness.dart';

/// Writes a PNG for review when RW_SHOTS names a folder (tools/export_review.sh style); otherwise does nothing.
Future<void> shot(WidgetTester tester, String name) async {
  final dir = Platform.environment['RW_SHOTS'];
  if (dir == null) return;
  final ro = tester.firstRenderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('shot')));
  await tester.runAsync(() async {
    final img = await ro.toImage(pixelRatio: 2);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    File('$dir/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}

Widget host(Widget child, {bool night = false, Size size = const Size(420, 760)}) => MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: (context, c) => RwScope(night: night, child: c!),
      home: RepaintBoundary(key: const ValueKey('shot'), child: SizedBox(width: size.width, height: size.height, child: child)),
    );

void main() {
  setUpAll(loadAppFonts);

  for (final night in [false, true]) {
    testWidgets('silent SOS strip: shows the live place, Seen puts it away (${night ? 'night' : 'day'})', (tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 300));
      final inbox = BeaconInbox(pid: 'p', keys: {});
      final now = DateTime(2026, 12, 15, 21, 4);
      await tester.pumpWidget(host(
          Builder(builder: (context) => Container(color: context.desk.board, child: Align(alignment: Alignment.topCenter, child: BeaconStrip(inbox: inbox, now: () => now)))),
          night: night, size: const Size(420, 300)));
      expect(find.byKey(const ValueKey('beacon-strip')), findsNothing);
      inbox.current = Beacon(on: true, at: now.subtract(const Duration(minutes: 2)), lat: 12.97, lon: 77.59, accuracy: 18, from: 'd');
      inbox.notifyListeners();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      expect(find.text('I need you'), findsOneWidget);
      expect(find.text('2 min ago'), findsOneWidget);
      expect(find.textContaining('within 18 m'), findsOneWidget);
      expect(find.byKey(const ValueKey('beacon-map')), findsOneWidget);
      await shot(tester, 'sos-strip-${night ? 'night' : 'day'}');
      await tester.tap(find.byKey(const ValueKey('beacon-seen')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byKey(const ValueKey('beacon-strip')), findsNothing);
      await tester.binding.setSurfaceSize(null);
    });

    testWidgets('time capsule: wax seal on a sealed capsule, the summary once open, and the writing tray '
        '(${night ? 'night' : 'day'})', (tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 760));
      var now = DateTime(2026, 12, 15, 9);
      final ops = <Map<String, Object?>>[];
      final writer = Keepsakes(send: ops.add, clock: () => now);
      final ks = Keepsakes(send: (_) {}, clock: () => now);
      final att = [
        for (final b in ['p1', 'p2', 'p3']) Att(kind: AttKind.photo, blob: b, key: Uint8List(32), hash: Uint8List(32), size: 1),
        Att(kind: AttKind.voice, blob: 'v1', key: Uint8List(32), hash: Uint8List(32), size: 1, ms: 9000),
      ];
      final cap = (await tester.runAsync(() => writer.write(title: 'Our first year', text: 'All of it.', openAt: DateTime(2027, 2, 14, 7), att: att)))!;
      await tester.runAsync(() => writer.write(title: 'Open when the mock is over', text: 'Proud of you.', openAt: DateTime(2026, 12, 18, 7)));
      for (final o in ops.where((o) => o['o'] == 'lt')) {
        ks.receive(o, own: false);
      }
      final open = ValueNotifier(true);
      final thread = Thread(link: LoopLink());
      await tester.pumpWidget(host(KeepsakesLayer(keepsakes: ks, thread: thread, open: open, clock: () => now, child: const SizedBox.expand()), night: night));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.byKey(const ValueKey('ks-letters')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pump(const Duration(milliseconds: 800));
      expect(find.text('Our first year'), findsOneWidget);
      expect(find.textContaining('4 sealed in'), findsOneWidget);
      await shot(tester, 'capsule-sealed-${night ? 'night' : 'day'}');

      // The day comes.
      now = DateTime(2027, 2, 14, 7, 1);
      writer.releaseDue();
      for (final o in ops.where((o) => o['o'] == 'ltk')) {
        ks.receive(o, own: false);
      }
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1000));
      expect(ks.letter(cap.id)!.att, hasLength(4));
      expect(find.textContaining('3 photos · 1 voice'), findsOneWidget);
      await shot(tester, 'capsule-open-${night ? 'night' : 'day'}');

      await tester.tap(find.byKey(const ValueKey('letter-new')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const ValueKey('day-year')), findsOneWidget);
      await shot(tester, 'capsule-write-${night ? 'night' : 'day'}');
      writer.dispose();
      ks.dispose();
      thread.dispose();
      await tester.binding.setSurfaceSize(null);
    });
  }

  testWidgets('the date knock: hold 1.5 s then three taps fires; taps alone, or too slow, do nothing', (tester) async {
    var fired = 0;
    TodaySignal.fire = () async {
      fired++;
      return true;
    };
    await tester.pumpWidget(const Directionality(
        textDirection: TextDirection.ltr, child: Center(child: DateKnock(key: ValueKey('d'), child: SizedBox(width: 200, height: 40)))));
    final d = find.byKey(const ValueKey('d'));
    for (var i = 0; i < 5; i++) {
      await tester.tap(d);
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(fired, 0, reason: 'plain taps');
    final g = await tester.startGesture(tester.getCenter(d));
    await tester.pump(const Duration(milliseconds: 1600));
    await g.up();
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(d);
    }
    await tester.pump(const Duration(milliseconds: 400));
    expect(fired, 1);
    // Armed, but too slow.
    final g2 = await tester.startGesture(tester.getCenter(d));
    await tester.pump(const Duration(milliseconds: 1600));
    await g2.up();
    await tester.pump(const Duration(seconds: 4));
    for (var i = 0; i < 3; i++) {
      await tester.tap(d);
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(fired, 1);
    TodaySignal.fire = null;
  });
}

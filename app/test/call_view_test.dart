import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/margin/call.dart';
import 'package:rankwise/margin/thread.dart';
import 'package:rankwise/ui/margin/call_view.dart';
import 'package:rankwise/ui/margin/thread_view.dart';
import 'package:rankwise/ui/theme.dart';

import 'call_test.dart' show FakeMedia;

void main() {
  testWidgets('the header buttons start a session; an incoming one is only a study slip, answered by the secret, and goes live', (tester) async {
    tester.view.physicalSize = const Size(900, 700) * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final (a, _) = LoopLink.pair();
    final thread = Thread(link: a, deviceId: 'me');
    final sent = <Map<String, Object?>>[];
    late FakeMedia media;
    final call = CallSession(
      deviceId: 'a1',
      ownDevices: () => {'a1'},
      media: () => media = FakeMedia(),
      send: (s, {to, ping = false}) async => sent.add(s),
    );
    bool? started;
    var exits = 0;
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: (context, c) => RwScope(night: false, child: c!),
      home: CallLayer(
        call: call,
        name: 'Doubt notes',
        onExit: () => exits++,
        child: ThreadView(thread: thread, name: 'Doubt notes', onCall: (v) => started = v),
      ),
    ));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('video-call')));
    expect(started, isTrue);
    await tester.tap(find.byKey(const ValueKey('voice-call')));
    expect(started, isFalse);

    await call.receive({'k': 'inv', 'c': 'x1', 'v': true}, from: 'b1', sentAt: DateTime.now());
    await tester.pump(const Duration(milliseconds: 400));
    // Nothing that looks like a call: no call screen, no call words, just a live doubt session slip.
    expect(find.byKey(const ValueKey('call-view')), findsNothing);
    expect(find.byKey(const ValueKey('session-card')), findsOneWidget);
    expect(find.textContaining(RegExp('call|answer|ring', caseSensitive: false)), findsNothing);
    expect(find.byKey(const ValueKey('decline')), findsOneWidget);

    // A plain tap on the slip, or a plain tap on the timer, only drops back to Practice.
    await tester.tap(find.byKey(const ValueKey('session-topic')));
    await tester.pump();
    expect(exits, 1);
    await tester.tap(find.byKey(const ValueKey('session-timer')));
    await tester.pump();
    expect(exits, 2);
    expect(call.phase, CallPhase.incoming);
    expect(sent.where((s) => s['k'] == 'acc'), isEmpty);

    // Long-press then one tap is not enough.
    await tester.longPress(find.byKey(const ValueKey('session-timer')));
    await tester.tap(find.byKey(const ValueKey('session-timer')));
    await tester.pump(const Duration(seconds: 3));
    expect(call.phase, CallPhase.incoming);
    await tester.tap(find.byKey(const ValueKey('session-timer')));
    await tester.pump();
    expect(exits, 3);

    // The secret: long-press the timer, then tap it twice.
    await tester.longPress(find.byKey(const ValueKey('session-timer')));
    await tester.tap(find.byKey(const ValueKey('session-timer')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const ValueKey('session-timer')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(exits, 3);
    expect(sent.last['k'], 'acc');
    expect(find.text('Connecting…'), findsOneWidget);

    await call.receive({'k': 'sdp', 'c': 'x1', 't': 'offer', 's': 'OFFER'}, from: 'b1', sentAt: DateTime.now());
    await tester.pump(const Duration(milliseconds: 100));
    expect(call.phase, CallPhase.live);
    expect(media.answeredVideo, isTrue);
    expect(find.byKey(const ValueKey('hang-up')), findsOneWidget);
    expect(find.byKey(const ValueKey('share')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('mute')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(call.muted, isTrue);

    await tester.tap(find.byKey(const ValueKey('hang-up')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Session ended'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('call-view')), findsNothing);

    call.dispose();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
    thread.dispose();
  });

  testWidgets('an unanswered session turned down with "Not now" just disappears, with no missed screen', (tester) async {
    tester.view.physicalSize = const Size(412, 915) * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final (a, _) = LoopLink.pair();
    final thread = Thread(link: a, deviceId: 'me');
    final sent = <Map<String, Object?>>[];
    final call = CallSession(deviceId: 'a1', ownDevices: () => {'a1'}, media: FakeMedia.new, send: (s, {to, ping = false}) async => sent.add(s));
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: (context, c) => RwScope(night: false, child: c!),
      home: CallLayer(call: call, name: 'Doubt notes', child: ThreadView(thread: thread, name: 'Doubt notes', onCall: (_) {})),
    ));
    await call.receive({'k': 'inv', 'c': 'x2', 'v': false}, from: 'b1', sentAt: DateTime.now());
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(const ValueKey('decline')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(sent.last['k'], 'dec');
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('session-card')), findsNothing);
    expect(find.byKey(const ValueKey('call-view')), findsNothing);

    call.dispose();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
    thread.dispose();
  });

  test('the secret needs a long press, then exactly two taps inside the window', () {
    var now = DateTime(2026, 12, 15, 20);
    final s = SessionKnock(clock: () => now);
    expect(s.tap(), isFalse);
    s.longPress();
    expect(s.tap(), isFalse);
    expect(s.tap(), isTrue);
    expect(s.armed, isFalse);
    s.longPress();
    expect(s.tap(), isFalse);
    now = now.add(SessionKnock.window + const Duration(milliseconds: 1));
    expect(s.tap(), isFalse);
    expect(s.tap(), isFalse);
  });
}

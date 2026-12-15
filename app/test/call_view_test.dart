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
  testWidgets('the header call buttons start a call; an incoming call shows answer and decline and goes live', (tester) async {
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
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: (context, c) => RwScope(night: false, child: c!),
      home: CallLayer(
        call: call,
        name: 'Asha',
        child: ThreadView(thread: thread, name: 'Asha', onCall: (v) => started = v),
      ),
    ));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('video-call')));
    expect(started, isTrue);
    await tester.tap(find.byKey(const ValueKey('voice-call')));
    expect(started, isFalse);

    await call.receive({'k': 'inv', 'c': 'x1', 'v': true}, from: 'b1', sentAt: DateTime.now());
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('call-view')), findsOneWidget);
    expect(find.text('Video call'), findsWidgets);
    expect(find.byKey(const ValueKey('decline')), findsOneWidget);
    expect(find.byKey(const ValueKey('answer-voice')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('answer')));
    await tester.pump(const Duration(milliseconds: 100));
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
    expect(find.text('Call ended'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('call-view')), findsNothing);

    call.dispose();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
    thread.dispose();
  });
}

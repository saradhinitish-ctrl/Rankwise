import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/margin/call.dart';
import 'package:rankwise/margin/thread.dart';
import 'package:rankwise/ui/margin/call_view.dart';
import 'package:rankwise/ui/margin/thread_view.dart';
import 'package:rankwise/ui/theme.dart';

import 'call_test.dart' show FakeMedia;
import 'support/ui_harness.dart';

/// The call screen in Day and Night, ringing and live (15). Regenerate deliberately with --update-goldens.
void main() {
  setUpAll(loadAppFonts);

  for (final night in [false, true]) {
    final mode = night ? 'night' : 'day';
    for (final size in [const Size(1100, 760), const Size(412, 915)]) {
      final form = size.width < 600 ? 'phone' : 'mac';
      testWidgets('call screen, $form, $mode', (tester) async {
        tester.view.physicalSize = size * 2;
        tester.view.devicePixelRatio = 2;
        addTearDown(tester.view.reset);
        await loadGrain(tester);
        final (a, _) = LoopLink.pair();
        final thread = Thread(link: a, deviceId: 'me');
        final call = CallSession(deviceId: 'a1', ownDevices: () => {'a1'}, media: FakeMedia.new, send: (s, {to, ping = false}) async {});
        await tester.pumpWidget(SizedBox.expand(
          key: const ValueKey('shot'),
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            builder: (context, c) => RwScope(night: night, child: c!),
            home: MediaQuery(
              data: MediaQueryData(size: size, disableAnimations: true),
              child: CallLayer(call: call, name: 'Doubt notes', child: ThreadView(thread: thread, name: 'Doubt notes', onCall: (_) {})),
            ),
          ),
        ));
        await tester.pump();
        await expectLater(find.byKey(const ValueKey('shot')), matchesGoldenFile('goldens/call_thread_${form}_$mode.png'));

        await call.receive({'k': 'inv', 'c': 'x', 'v': true}, from: 'b1', sentAt: DateTime.now());
        await tester.pump(const Duration(milliseconds: 400));
        await expectLater(find.byKey(const ValueKey('shot')), matchesGoldenFile('goldens/call_incoming_${form}_$mode.png'));

        await call.answer(withVideo: false);
        await call.receive({'k': 'sdp', 'c': 'x', 't': 'offer', 's': 'OFFER'}, from: 'b1', sentAt: DateTime.now());
        await call.receive({'k': 'st', 'c': 'x', 'mu': true, 'cam': false, 'scr': false}, from: 'b1', sentAt: DateTime.now());
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump(const Duration(milliseconds: 400));
        await expectLater(find.byKey(const ValueKey('shot')), matchesGoldenFile('goldens/call_live_${form}_$mode.png'));

        call.dispose();
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 6));
        thread.dispose();
      });
    }
  }
}

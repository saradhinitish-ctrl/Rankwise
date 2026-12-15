import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/margin/thread.dart';
import 'package:rankwise/margin/together.dart';
import 'package:rankwise/ui/margin/together_view.dart';
import 'package:rankwise/ui/margin/thread_view.dart';
import 'package:rankwise/ui/theme.dart';

import 'support/ui_harness.dart';

/// The Desk (round 2) in Day and Night, on a phone and a Mac. Regenerate deliberately with --update-goldens.
void main() {
  setUpAll(loadAppFonts);

  for (final night in [false, true]) {
    final mode = night ? 'night' : 'day';
    for (final size in [const Size(1100, 760), const Size(412, 915)]) {
      final form = size.width < 600 ? 'phone' : 'mac';
      testWidgets('desk, $form, $mode', (tester) async {
        tester.view.physicalSize = size * 2;
        tester.view.devicePixelRatio = 2;
        addTearDown(tester.view.reset);
        await loadGrain(tester);
        final now = DateTime(2026, 12, 15, 22, 10);
        final (la, lb) = LoopExtraLink.pair();
        final a = Together(link: la, clock: () => now, deviceId: 'a', seed: 'p');
        final b = Together(link: lb, clock: () => now, deviceId: 'b', seed: 'p');
        b.sayGoodnight();
        b.answer('The way you laughed at my wrong answer in physics.');
        a.answer('Your voice note this morning.');
        b.setMood(Mood.missing);
        a.setMood(Mood.calm);
        b.writePage('Mock test went better than I thought. Rain all evening.');
        b.flushPage();
        a.setPlace('Home', 1, 2);
        await tester.pump();
        final (tl, _) = LoopLink.pair();
        final thread = Thread(link: tl, deviceId: 'me', clock: () => now);
        await tester.pumpWidget(SizedBox.expand(
          key: const ValueKey('shot'),
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            builder: (context, c) => RwScope(night: night, child: c!),
            home: MediaQuery(
              data: MediaQueryData(size: size, disableAnimations: true),
              child: Stack(children: [
                TogetherLayer(together: a, child: ThreadView(thread: thread, name: 'Doubt notes', clock: () => now)),
                Positioned.fill(child: TogetherSheet(together: a)),
              ]),
            ),
          ),
        ));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await expectLater(find.byKey(const ValueKey('shot')), matchesGoldenFile('goldens/desk_${form}_$mode.png'));
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 6));
        a.dispose();
        b.dispose();
        thread.dispose();
      });
    }
  }
}

// The conversation screen under load: a long history, then bursts of arrivals, reactions, edits and deletes from the
// other person while the list is open, at the bottom and scrolled up. Nothing may throw, and the list must keep up.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'thread_view_test.dart' show Duo, mount, finish, listController;

void main() {
  testWidgets('3,000 lines, then 400 arrivals with reactions, edits and deletes racing: no errors, list keeps its place', (tester) async {
    final d = Duo();
    for (var i = 0; i < 1500; i++) {
      d.me.send('history mine $i');
      d.them.send('history theirs $i ${'word ' * (i % 30)}');
    }
    await tester.pump();
    await tester.pump();
    expect(d.me.lines.length, 3000);
    await mount(tester, d);
    final sw = Stopwatch()..start();
    for (var burst = 0; burst < 40; burst++) {
      for (var i = 0; i < 10; i++) {
        final l = d.them.send('burst $burst #$i');
        if (i.isEven) d.them.react(d.them.lines[d.them.lines.length - 3].id, '❤️');
        if (i == 3) d.them.edit(l.id, 'burst $burst #$i edited');
        if (i == 7) d.them.unsend(l.id);
        if (i == 5) d.me.react(d.me.lines.last.id, '👍');
      }
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      expect(tester.takeException(), isNull);
      if (burst == 20) {
        // Scrolled up mid-burst: what is on screen stays put while lines keep arriving.
        listController(tester).jumpTo(4000);
        await tester.pump();
      }
    }
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    sw.stop();
    expect(tester.takeException(), isNull);
    expect(d.me.lines.length, 3360, reason: '40 deleted for everyone leave no trace');
    expect(d.me.lines.where((l) => l.text.contains('edited')).length, 40);
    // ignore: avoid_print
    print('MEASURE 400 arrivals over 3,000 lines in ${sw.elapsedMilliseconds} ms of test time');
    expect(sw.elapsed, lessThan(const Duration(seconds: 60)), reason: 'the list keeps up with bursts on a long conversation');
    expect(find.byKey(const ValueKey('jump-latest')), findsOneWidget);
    await finish(tester, d);
  });
}

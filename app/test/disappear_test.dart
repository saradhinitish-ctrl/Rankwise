import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/margin/thread.dart';

import 'thread_test.dart' show Pair;

void main() {
  testWidgets('disappearing messages: shared setting with a notice, sender timer from send, reader timer from read (11.22)', (tester) async {
    final p = Pair();
    p.me.send('kept');
    await tester.pump();
    p.now = p.now.add(const Duration(seconds: 5));
    p.me.setDisappearing(const Duration(hours: 24));
    await tester.pump();
    expect(p.them.disappearAfter, const Duration(hours: 24));
    expect(p.me.lines.where((l) => l.isNote), hasLength(1));
    expect(p.them.lines.where((l) => l.isNote), hasLength(1));

    p.now = p.now.add(const Duration(seconds: 5));
    final l = p.me.send('goes');
    await tester.pump();
    expect(l.ttl, 86400);
    final theirs = p.them.byId(l.id)!;
    expect(theirs.ttl, 86400);

    p.now = p.now.add(const Duration(hours: 10));
    p.them.seen(theirs.id); // read 10 h after it was sent
    await tester.pump(const Duration(seconds: 2));

    p.now = p.now.add(const Duration(hours: 15)); // 25 h after send, 15 h after read
    expect(p.me.sweep(), 1);
    expect(p.me.byId(l.id), isNull);
    expect(p.them.sweep(), 0, reason: 'the reader still has 9 hours');
    p.now = p.now.add(const Duration(hours: 10));
    expect(p.them.sweep(), 1);
    expect(p.them.lines.map((x) => x.text), contains('kept'), reason: 'lines from before the change stay');

    p.them.setDisappearing(Duration.zero);
    await tester.pump();
    expect(p.me.disappearAfter, Duration.zero);
    expect(p.me.send('after').ttl, 0);
    await tester.pump();
    p.dispose();
  });

  testWidgets('a late, older timer change does not override a newer one', (tester) async {
    final p = Pair();
    p.a.peerUp = false;
    p.me.setDisappearing(const Duration(days: 7));
    await tester.pump();
    p.now = p.now.add(const Duration(minutes: 1));
    p.them.setDisappearing(const Duration(days: 90));
    await tester.pump();
    p.a.peerUp = true;
    p.a.releaseHeld();
    await tester.pump();
    expect(p.them.disappearAfter, const Duration(days: 90));
    expect(p.me.disappearAfter, const Duration(days: 90));
    p.dispose();
  });
}

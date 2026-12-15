import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/margin/thread.dart';
import 'package:rankwise/margin/together.dart';
import 'package:rankwise/ui/margin/together_view.dart' show paceFromTaps;

/// Two people (a, b) and a second device of a's (a2), with a settable clock.
class Rig {
  Rig() {
    final la = LoopExtraLink(), lb = LoopExtraLink(), la2 = LoopExtraLink();
    la.theirs.add(lb);
    la2.theirs.add(lb);
    lb.theirs.addAll([la, la2]);
    la.mine.add(la2);
    la2.mine.add(la);
    links = (la, lb, la2);
    a = Together(link: la, clock: () => now, deviceId: 'a', seed: 'pair1', store: sa);
    b = Together(link: lb, clock: () => now, deviceId: 'b', seed: 'pair1');
    a2 = Together(link: la2, clock: () => now, deviceId: 'a2', seed: 'pair1');
  }
  DateTime now = DateTime(2026, 12, 15, 21, 0);
  final sa = MemoryThreadStore();
  late final (LoopExtraLink, LoopExtraLink, LoopExtraLink) links;
  late final Together a, b, a2;
}

Future<void> settle() => Future<void>.delayed(Duration.zero);

void main() {
  test('mood reaches the other side as weather, and my other device as mine', () async {
    final r = Rig();
    int? forecast = -9;
    r.b.onTheirMood = (m) => forecast = m?.index;
    r.a.setMood(Mood.missing);
    await settle();
    expect(r.b.theirMood, Mood.missing);
    expect(forecast, Mood.missing.index);
    expect(r.a2.myMood, Mood.missing);
    r.a.setMood(null);
    await settle();
    expect(r.b.theirMood, isNull);
    expect(forecast, isNull);
  });

  test('an older mood that arrives late does not win', () async {
    final r = Rig();
    r.a.setMood(Mood.calm);
    await settle();
    r.now = r.now.add(const Duration(minutes: 1));
    r.a.setMood(Mood.tired);
    await settle();
    // An op with an older time (sent earlier, delivered later) arrives now: it loses.
    final late = LoopExtraLink()..theirs.add(r.links.$2);
    await late.push([
      {'o': 'mw', 'v': Mood.bright.index, 'at': r.now.subtract(const Duration(minutes: 5)).millisecondsSinceEpoch, 'u': 'old-1'}
    ]);
    await settle();
    expect(r.b.theirMood, Mood.tired);
  });

  test('good night completes only when both say it, and builds a streak', () async {
    final r = Rig();
    r.a.sayGoodnight();
    await settle();
    expect(r.a.goodnightDone, isFalse);
    expect(r.b.theySaidGoodnight, isTrue);
    expect(r.a2.saidGoodnight, isTrue, reason: 'my other device knows I said it');
    expect(r.links.$1.pings, 1, reason: 'a good night may ping their locked phone');
    r.now = DateTime(2026, 12, 16, 0, 40); // after midnight still counts for the evening of the 15th
    r.b.sayGoodnight();
    await settle();
    expect(r.a.goodnightDone, isTrue);
    expect(r.b.goodnightDone, isTrue);
    expect(r.a.streak, 1);

    r.now = DateTime(2026, 12, 16, 22, 0);
    expect(r.a.streak, 1, reason: 'tonight not done yet: the streak still counts last night');
    r.a.sayGoodnight();
    r.b.sayGoodnight();
    await settle();
    expect(r.a.streak, 2);
    expect(r.b.streak, 2);

    r.now = DateTime(2026, 12, 18, 22, 0); // skipped the 17th
    expect(r.a.streak, 0);
    expect(r.a.longestStreak, 2);
  });

  test('saying good night twice sends it once', () async {
    final r = Rig();
    r.a.sayGoodnight();
    r.a.sayGoodnight();
    await settle();
    expect(r.links.$1.pings, 1);
  });

  test('daily question: same for both; theirs shows only once both answered; closed after', () async {
    final r = Rig();
    expect(r.a.todaysQuestion, r.b.todaysQuestion);
    expect(r.b.answer('the rain'), isTrue);
    await settle();
    expect(r.a.todaysAnswers.theirs?.text, 'the rain');
    expect(r.a.revealed(r.a.today), isFalse, reason: 'I have not answered yet');
    expect(r.a.answer('   '), isFalse);
    expect(r.a.answer('your voice'), isTrue);
    await settle();
    expect(r.a.revealed(r.a.today), isTrue);
    expect(r.b.revealed(r.b.today), isTrue);
    expect(r.b.todaysAnswers.theirs?.text, 'your voice');
    expect(r.a2.todaysAnswers.mine?.text, 'your voice');
    expect(r.a.answer('changed my mind'), isFalse, reason: 'closed once both answered');
    expect(r.a.answeredDays, [r.a.today]);
  });

  test('daily questions vary across days', () {
    final g = Rig().a;
    final qs = {for (var d = 1; d <= 28; d++) g.questionFor('2027-02-${d.toString().padLeft(2, '0')}')};
    expect(qs.length, greaterThan(10));
  });

  test('our page: my side mirrors to my devices, theirs arrives on theirs; last write wins', () {
    fakeAsync((fa) {
      final r = Rig();
      r.a.writePage('Today I');
      r.a.writePage('Today I missed');
      fa.elapse(const Duration(seconds: 1));
      fa.flushMicrotasks();
      expect(r.b.pages[r.b.today]?.theirs?.text, 'Today I missed');
      expect(r.a2.pages[r.a2.today]?.mine?.text, 'Today I missed');
      expect(r.a.queued, 0);
      r.now = r.now.add(const Duration(seconds: 5));
      r.a2.writePage('Today I missed you');
      fa.elapse(const Duration(seconds: 1));
      fa.flushMicrotasks();
      expect(r.a.pages[r.a.today]?.mine?.text, 'Today I missed you');
      expect(r.b.pages[r.b.today]?.theirs?.text, 'Today I missed you');
      r.a.dispose();
      r.b.dispose();
      r.a2.dispose();
    });
  });

  test('focus pulse is live: it beats on their side, stops on release, and a stale one is ignored', () async {
    final r = Rig();
    await r.a.pulse(64);
    await settle();
    expect(r.b.theirPulse?.bpm, 64);
    expect(r.a2.theirPulse, isNull, reason: 'my own rhythm never beats on my other device');
    await r.a.pulse(0);
    await settle();
    expect(r.b.theirPulse, isNull);

    // A pulse that sat in a mailbox is not replayed later.
    final stale = LoopExtraLink()..theirs.add(r.links.$2);
    await stale.push([
      {'o': 'hb', 'b': 70, 'at': r.now.subtract(const Duration(minutes: 3)).millisecondsSinceEpoch, 'u': 'old-hb'}
    ]);
    await settle();
    expect(r.b.theirPulse, isNull);
    r.a.dispose();
    r.b.dispose();
  });

  test('focus pulse ends by itself after the limit', () {
    fakeAsync((fa) {
      final r = Rig();
      unawaited(r.a.pulse(80));
      fa.flushMicrotasks();
      expect(r.b.theirPulse?.bpm, 80);
      fa.elapse(Together.maxPulse + const Duration(seconds: 1));
      expect(r.b.theirPulse, isNull);
      r.b.dispose();
    });
  });

  test('pace from taps uses the median gap', () {
    final t0 = DateTime(2026);
    List<DateTime> at(List<int> ms) => [for (final m in ms) t0.add(Duration(milliseconds: m))];
    expect(paceFromTaps(at([0, 800])), isNull);
    expect(paceFromTaps(at([0, 800, 1600, 2400])), 75);
    expect(paceFromTaps(at([0, 1000, 2000, 2100, 3100])), 60, reason: 'one double tap does not throw it off');
  });

  test('a screenshot attempt is told to the other side only', () async {
    final r = Rig();
    final seen = <String>[];
    r.b.onCapture = (n) => seen.add(n.kind);
    var mine = 0;
    r.a2.onCapture = (_) => mine++;
    r.a.captured('shot');
    await settle();
    expect(seen, ['shot']);
    expect(mine, 0);
    expect(r.b.captures.single.kind, 'shot');
  });

  test('ops wait while offline and go out in order when the link is back', () {
    fakeAsync((fa) {
      final r = Rig();
      r.links.$1.up = false;
      r.a.setMood(Mood.calm);
      r.a.sayGoodnight();
      fa.flushMicrotasks();
      expect(r.a.queued, 2);
      expect(r.b.theirMood, isNull);
      r.links.$1.up = true;
      fa.elapse(const Duration(seconds: 2));
      fa.flushMicrotasks();
      expect(r.a.queued, 0);
      expect(r.b.theirMood, Mood.calm);
      expect(r.b.theySaidGoodnight, isTrue);
      r.a.dispose();
    });
  });

  test('state survives a restart, including ops not yet sent', () async {
    final r = Rig();
    r.a.setMood(Mood.bright);
    r.a.setPlace('Home', 12.97, 77.59);
    r.links.$1.up = false;
    r.a.sayGoodnight();
    await settle();
    await r.a.save();
    final back = Together(link: r.links.$1, clock: () => r.now, deviceId: 'a', seed: 'pair1', store: r.sa);
    await back.restore();
    expect(back.myMood, Mood.bright);
    expect(back.saidGoodnight, isTrue);
    expect(back.places['Home'], (12.97, 77.59));
    expect(back.queued, 1);
    r.links.$1.up = true;
    back.reconnected();
    await settle();
    await settle();
    expect(r.b.theySaidGoodnight, isTrue);
  });

  test('place letters: distance check, and opening is shared with the sender and my devices', () async {
    final r = Rig();
    r.b.setPlace('Home', 12.9716, 77.5946);
    expect(r.b.near('Home', 12.9720, 77.5950), isTrue); // ~60 m
    expect(r.b.near('Home', 12.9900, 77.5946), isFalse); // ~2 km
    expect(r.b.near('College', 12.9716, 77.5946), isFalse, reason: 'a place not marked here never opens');
    expect(Together.distanceM(0, 0, 0, 1), closeTo(111195, 50));
    r.b.openLetter('line-1');
    await settle();
    expect(r.a.isOpen('line-1'), isTrue);
    expect(r.a2.isOpen('line-1'), isTrue);
  });

  test('places are never sent anywhere', () async {
    final r = Rig();
    r.a.setPlace('Home', 1, 2);
    await settle();
    expect(r.a.queued, 0);
    expect(r.b.snapshot(), isNot(contains('Home')));
    expect(r.a2.places, isEmpty);
    expect(r.a.snapshot(), contains('Home'), reason: 'kept, sealed, on this device');
  });

  group('a place letter line', () {
    test('carries its place to the other side and is never forwarded', () async {
      final (la, lb) = LoopLink.pair();
      final a = Thread(link: la, deviceId: 'a'), b = Thread(link: lb, deviceId: 'b');
      final l = a.send('', lock: {'pl': 'Home'});
      await settle();
      await settle();
      final theirs = b.byId(l.id)!;
      expect(theirs.place, 'Home');
      expect(b.forward(l.id), isNull);
      expect(Line.fromJson(theirs.toJson()).place, 'Home');
      a.dispose();
      b.dispose();
    });

    test('a capture note stays on this device', () async {
      final (la, lb) = LoopLink.pair();
      final a = Thread(link: la, deviceId: 'a'), b = Thread(link: lb, deviceId: 'b');
      a.addLocalNote({'k': 'ss', 's': 'shot'});
      await settle();
      expect(a.lines.single.isNote, isTrue);
      expect(b.lines, isEmpty);
      a.dispose();
      b.dispose();
    });
  });
}

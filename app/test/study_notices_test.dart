import 'dart:io';
import 'dart:math';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/practice/reminders.dart';
import 'package:rankwise/practice/study_notices.dart';
import 'support/ui_harness.dart';

class FakeSink implements NoticeSink {
  final Map<int, (String, String)> shown = {};
  final List<String> log = [];
  @override
  Future<void> show(int id, String text, String route) async {
    shown[id] = (text, route);
    log.add('show $id $text');
  }

  @override
  Future<void> cancel(int id) async {
    shown.remove(id);
    log.add('cancel $id');
  }
}

void main() {
  final c = loadContent();
  final pool = ReminderPool.parse(File('../shared/notifications.json').readAsStringSync());
  final cue = pool.cueByTerm("Kirchhoff's laws")!;
  final t0 = DateTime(2026, 12, 13, 20);

  (StudyNotices, FakeSink, void Function(Duration)) make() {
    var now = t0;
    var mem = ReminderMemory();
    final sink = FakeSink();
    final n = StudyNotices(
      sink: sink,
      writer: ReminderWriter(pool, c, random: Random(1)),
      facts: () async => ReminderFacts(dailyUnits: [for (final q in c.dailySet(t0)) q.unit], unseenByUnit: {for (final u in c.units) u.id: 9}, streak: 4, left: 6),
      loadMemory: () async => mem,
      saveMemory: (m) async => mem = m,
      clock: () => now,
    )..cue = cue;
    return (n, sink, (d) => now = now.add(d));
  }

  test('a line pings once per burst, with the cue term, opening that chapter', () async {
    final (n, sink, _) = make();
    await n.arrival(t0);
    await n.arrival(t0.add(const Duration(minutes: 1)));
    await n.arrival(t0.add(const Duration(minutes: 4)));
    expect(sink.shown.length, 1);
    final (text, route) = sink.shown.values.single;
    expect(text, contains("Kirchhoff's laws"));
    expect(route, endsWith(':phy-current-electricity'));
    n.dispose();
  });

  test('nothing pings while the private area is open here; opening it takes back every ping', () async {
    final (n, sink, _) = make();
    await n.arrival(t0);
    expect(sink.shown, hasLength(1));
    n.privateOpen = true;
    await Future<void>.delayed(Duration.zero);
    expect(sink.shown, isEmpty);
    await n.arrival(t0.add(const Duration(minutes: 30)));
    expect(sink.shown, isEmpty);
    n.privateOpen = false;
    await n.arrival(t0.add(const Duration(minutes: 31)));
    expect(sink.shown, isEmpty, reason: 'the burst that started while open is still going');
    await n.arrival(t0.add(const Duration(minutes: 45)));
    expect(sink.shown, hasLength(1));
    n.dispose();
  });

  test('read on another device takes pings back', () async {
    final (n, sink, _) = make();
    await n.arrival(t0);
    await n.clearPings();
    expect(sink.shown, isEmpty);
    expect(sink.log.last, startsWith('cancel'));
    n.dispose();
  });

  test('every ping is taken back after 30 minutes at the latest', () {
    fakeAsync((fa) {
      final (n, sink, _) = make();
      n.arrival(t0);
      fa.flushMicrotasks();
      expect(sink.shown, hasLength(1));
      fa.elapse(const Duration(minutes: 29));
      expect(sink.shown, hasLength(1));
      fa.elapse(const Duration(minutes: 1, seconds: 1));
      expect(sink.shown, isEmpty);
      n.dispose();
    });
  });

  test('no cue chosen, or "Ping on this device" off: no ping', () async {
    final (n, sink, _) = make();
    n.cue = null;
    await n.arrival(t0);
    final (m, sink2, _) = make();
    m.pingHere = false;
    await m.arrival(t0);
    expect(sink.shown, isEmpty);
    expect(sink2.shown, isEmpty);
  });

  test('the daily study reminder never carries the cue term, and uses the study id', () async {
    final (n, sink, advance) = make();
    for (var i = 0; i < 40; i++) {
      final r = (await n.study())!;
      expect(cue.inText(r.text), isFalse);
      expect(sink.shown.keys, contains(StudyNotices.studyId));
      advance(const Duration(hours: 7));
    }
  });

  test('a tapped notification hands its route to Practice', () {
    final (n, _, _) = make();
    n.tapped('formulas:phy-optics');
    expect(n.opened.value, 'formulas:phy-optics');
  });

  test('the daily reminder fires once a day, at or after the chosen minute', () async {
    var now = DateTime(2026, 12, 13, 17, 59);
    var fired = 0;
    final clock = ReminderClock(fire: () async => fired++, minuteOfDay: () async => 18 * 60, lastDay: null, saveLastDay: (_) async {}, clock: () => now);
    await clock.tick();
    expect(fired, 0);
    now = DateTime(2026, 12, 13, 18, 0);
    await clock.tick();
    await clock.tick();
    expect(fired, 1);
    now = DateTime(2026, 12, 14, 9);
    await clock.tick();
    expect(fired, 1);
    now = DateTime(2026, 12, 14, 21);
    await clock.tick();
    expect(fired, 2);
    final off = ReminderClock(fire: () async => fired++, minuteOfDay: () async => null, lastDay: null, saveLastDay: (_) async {}, clock: () => now);
    await off.tick();
    expect(fired, 2);
  });
}

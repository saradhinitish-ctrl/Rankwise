import 'dart:io';
import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/practice/db.dart';
import 'package:rankwise/practice/reminders.dart';
import 'package:rankwise/practice/repo.dart';
import 'support/ui_harness.dart';

final pool = ReminderPool.parse(File('../shared/notifications.json').readAsStringSync());

void main() {
  final c = loadContent();
  final start = DateTime(2026, 12, 13, 9);

  ReminderFacts rich() => ReminderFacts(
        dailyUnits: [for (final q in c.dailySet(start)) q.unit],
        unseenByUnit: {for (final u in c.units) u.id: 7},
        lastSeenDays: {for (final u in c.units.take(10)) u.id: 4},
        wrongByUnit: {for (final u in c.units.take(5)) u.id: c.forUnit(u.id).first.id},
        mocks: const [(id: 'jee-1', title: 'JEE Main Mock 1', wrong: 12)],
        streak: 12,
        left: 4,
      );

  group('14.1 pool', () {
    test('at least 40 templates across 8 families, plus cue templates and 20 cue terms', () {
      expect(pool.templates.length, greaterThanOrEqualTo(40));
      expect(pool.familyCount, 8);
      expect(pool.cueTemplates, isNotEmpty);
      expect(pool.cues.length, greaterThanOrEqualTo(20));
      for (final cue in pool.cues) {
        expect(c.unitById[cue.unit], isNotNull, reason: '${cue.term} opens a real chapter');
      }
    });

    test('no template is left unfilled, and never a word the strings scan forbids', () {
      final w = ReminderWriter(pool, c, random: Random(1));
      final mem = ReminderMemory();
      for (var i = 0; i < 400; i++) {
        final r = w.study(rich(), start.add(Duration(minutes: 7 * i)), mem)!;
        expect(r.text, isNot(contains('{')), reason: r.toString());
        expect(RegExp(r'\b(room|chat|message|partner|girlfriend|secret|hidden)\b', caseSensitive: false).hasMatch(r.text), isFalse);
      }
    });
  });

  group('14.1 rules', () {
    test('never the same template twice in a row; never the same chapter within 6 hours', () {
      final w = ReminderWriter(pool, c, random: Random(7));
      final mem = ReminderMemory();
      String? last;
      final unitAt = <String, DateTime>{};
      for (var i = 0; i < 500; i++) {
        final now = start.add(Duration(minutes: 11 * i));
        final r = w.study(rich(), now, mem)!;
        expect(r.template, isNot(last));
        last = r.template;
        if (r.unit != null) {
          final prev = unitAt[r.unit!];
          if (prev != null) expect(now.difference(prev), greaterThanOrEqualTo(const Duration(hours: 6)), reason: r.toString());
          unitAt[r.unit!] = now;
          expect(r.text, contains(c.unitById[r.unit!]!.name));
        }
      }
    });

    test('every reminder opens a screen that really exists', () {
      final w = ReminderWriter(pool, c, random: Random(3));
      final mem = ReminderMemory();
      final f = rich();
      for (var i = 0; i < 300; i++) {
        final r = w.study(f, start.add(Duration(hours: i)), mem)!;
        final parts = r.route.split(':');
        switch (parts.first) {
          case 'today' || 'daily':
            break;
          case 'unit':
            expect(c.forUnit(parts[1]), isNotEmpty);
          case 'formulas':
            expect(c.unitById[parts[1]]!.formulas, isNotEmpty);
          case 'question':
            expect(c.questions.any((q) => q.id == parts[1]), isTrue);
          case 'mock':
            expect(f.mocks.map((m) => m.id), contains(parts[1]));
          default:
            fail('unknown route ${r.route}');
        }
      }
    });

    test('a fresh install still gets reminders, all about things that exist', () {
      final w = ReminderWriter(pool, c, random: Random(5));
      final mem = ReminderMemory();
      final f = ReminderFacts(dailyUnits: [for (final q in c.dailySet(start)) q.unit], unseenByUnit: {for (final u in c.units) u.id: c.forUnit(u.id).length}, left: 20);
      for (var i = 0; i < 50; i++) {
        final r = w.study(f, start.add(Duration(hours: i)), mem)!;
        expect(r.family, isNot(anyOf('solution', 'mock', 'revision')));
        expect(r.text, isNot(contains('0-day')));
      }
    });

    test('memory survives a restart', () {
      final m = ReminderMemory(lastTemplate: 'daily-2', unitAt: {'phy-optics': start});
      final back = ReminderMemory.fromJson(m.toJson());
      expect(back.lastTemplate, 'daily-2');
      expect(back.unitAt['phy-optics'], start);
    });
  });

  group('14.2 cue word', () {
    test('every ping contains the cue term; real reminders never do', () {
      for (final cue in pool.cues) {
        final w = ReminderWriter(pool, c, random: Random(cue.key.hashCode));
        final mem = ReminderMemory();
        for (var i = 0; i < 60; i++) {
          final now = start.add(Duration(minutes: 13 * i));
          final s = w.study(rich(), now, mem, cue: cue)!;
          expect(cue.inText(s.text), isFalse, reason: '${cue.term} leaked into "${s.text}"');
          final p = w.ping(rich(), now, mem, cue);
          expect(p.text, contains(cue.term));
          expect(p.route.split(':').last, cue.unit);
        }
      }
    });

    test('pings never repeat a template twice in a row, even interleaved with study reminders', () {
      final w = ReminderWriter(pool, c, random: Random(11));
      final mem = ReminderMemory();
      final cue = pool.cues.first;
      String? last;
      for (var i = 0; i < 200; i++) {
        final r = i % 3 == 0 ? w.study(rich(), start.add(Duration(minutes: i)), mem, cue: cue)! : w.ping(rich(), start.add(Duration(minutes: i)), mem, cue);
        expect(r.template, isNot(last));
        last = r.template;
      }
    });
  });

  group('14.1 rate', () {
    test('one ping per burst: lines inside 10 minutes of the previous line do not ping', () {
      final g = PingGate();
      expect(g.arrive(start), isTrue);
      expect(g.arrive(start.add(const Duration(minutes: 2))), isFalse);
      expect(g.arrive(start.add(const Duration(minutes: 9))), isFalse);
      expect(g.arrive(start.add(const Duration(minutes: 18))), isFalse, reason: 'only 9 quiet minutes');
      expect(g.arrive(start.add(const Duration(minutes: 28))), isTrue, reason: '10 quiet minutes');
    });

    test('never more than 6 pings an hour', () {
      final g = PingGate();
      var pings = 0;
      for (var i = 0; i < 6; i++) {
        if (g.arrive(start.add(Duration(minutes: 10 * i)))) pings++;
      }
      // 6 in 50 minutes; the 7th at 60 minutes is when the first leaves the window
      expect(pings, 6);
      final g2 = PingGate();
      final times = [for (var i = 0; i < 12; i++) start.add(Duration(minutes: 10 * i, seconds: -i))];
      final got = [for (final t in times) if (g2.arrive(t)) t];
      for (final t in got) {
        expect(got.where((x) => !x.isAfter(t) && t.difference(x) < const Duration(hours: 1)).length, lessThanOrEqualTo(6));
      }
    });
  });

  test('facts come from real Practice data', () async {
    var clock = start;
    final repo = PracticeRepo(PracticeDb.memory(), c, clock: () => clock);
    final q = c.questions.first;
    clock = start.subtract(const Duration(days: 5));
    await repo.record(q, correct: false, timeMs: 30000, mode: 'practice');
    clock = start;
    final f = await ReminderFacts.from(repo, start);
    expect(f.wrongByUnit[q.unit], q.id);
    expect(f.lastSeenDays[q.unit], 5);
    expect(f.unseenByUnit[q.unit], c.forUnit(q.unit).length - 1);
    expect(f.dailyUnits, isNotEmpty);
    await repo.db.close();
  });
}

import 'package:drift/drift.dart';

import 'analytics.dart';
import 'content.dart';
import 'db.dart';
import 'mock.dart';
import 'progress.dart';

class UnitStats {
  const UnitStats({required this.attempted, required this.correct, required this.level, required this.timeMs});
  final int attempted, correct, timeMs;
  final Proficiency level;
  double get accuracy => attempted == 0 ? 0 : correct / attempted;
}

/// Totals for the Stats screen (6.2): all from recorded attempts.
class StatsSummary {
  const StatsSummary({required this.solved, required this.correct, required this.timeMs, required this.days, required this.perDaySubject});
  final int solved, correct, timeMs, days;

  /// dayIndex → subject id → questions answered that day.
  final Map<int, Map<String, int>> perDaySubject;
  double get accuracy => solved == 0 ? 0 : correct / solved;
}

/// Practice filters (6.2).
class PracticeFilter {
  const PracticeFilter({this.subjectId, this.unitId, this.difficulty, this.kind, this.unattemptedOnly = false});
  final String? subjectId, unitId, kind;
  final int? difficulty;
  final bool unattemptedOnly;

  PracticeFilter copyWith({String? Function()? subjectId, String? Function()? unitId, int? Function()? difficulty,
          String? Function()? kind, bool? unattemptedOnly}) =>
      PracticeFilter(
        subjectId: subjectId == null ? this.subjectId : subjectId(),
        unitId: unitId == null ? this.unitId : unitId(),
        difficulty: difficulty == null ? this.difficulty : difficulty(),
        kind: kind == null ? this.kind : kind(),
        unattemptedOnly: unattemptedOnly ?? this.unattemptedOnly,
      );

  List<Question> apply(Content c, Set<String> attempted) => [
        for (final q in c.questions)
          if ((subjectId == null || c.unitById[q.unit]?.subjectId == subjectId) &&
              (unitId == null || q.unit == unitId) &&
              (difficulty == null || q.difficulty == difficulty) &&
              (kind == null || q.kind == kind) &&
              (!unattemptedOnly || !attempted.contains(q.id)))
            q,
      ];
}

/// Reads and writes Practice progress. All numbers come from recorded attempts.
class PracticeRepo {
  PracticeRepo(this.db, this.content, {DateTime Function()? clock}) : now = clock ?? DateTime.now;
  final PracticeDb db;
  final Content content;
  final DateTime Function() now;

  /// Bumped after every write so screens can rebuild.
  int revision = 0;

  Future<void> record(Question q, {required bool correct, required int timeMs, required String mode, String answer = ''}) async {
    final t = now();
    await db.into(db.attempts).insert(AttemptsCompanion.insert(
        questionId: q.id, unitId: q.unit, correct: correct, timeMs: timeMs, at: t.millisecondsSinceEpoch, mode: mode, answer: Value(answer)));
    // Wrong answers and bookmarked questions enter spaced repetition; existing ones move on their schedule.
    final existing = await (db.select(db.reviews)..where((r) => r.questionId.equals(q.id))).getSingleOrNull();
    if (existing != null || !correct) {
      final s = Sm2(ease: existing?.ease ?? 2.5, interval: existing?.interval ?? 0, reps: existing?.reps ?? 0).next(correct: correct);
      await db.into(db.reviews).insertOnConflictUpdate(ReviewsCompanion.insert(
          questionId: q.id, ease: Value(s.ease), interval: Value(s.interval), reps: Value(s.reps), dueDay: dayIndex(t) + s.interval));
    }
    revision++;
  }

  Future<bool> isBookmarked(String qid) async =>
      (await (db.select(db.bookmarks)..where((b) => b.questionId.equals(qid))).getSingleOrNull()) != null;

  Future<void> setBookmark(String qid, bool on) async {
    if (on) {
      await db.into(db.bookmarks).insertOnConflictUpdate(BookmarksCompanion.insert(questionId: qid, at: now().millisecondsSinceEpoch));
      final existing = await (db.select(db.reviews)..where((r) => r.questionId.equals(qid))).getSingleOrNull();
      if (existing == null) {
        await db.into(db.reviews).insert(ReviewsCompanion.insert(questionId: qid, dueDay: dayIndex(now()) + 1));
      }
    } else {
      await (db.delete(db.bookmarks)..where((b) => b.questionId.equals(qid))).go();
    }
    revision++;
  }

  Future<List<Question>> bookmarked() async {
    final rows = await (db.select(db.bookmarks)..orderBy([(b) => OrderingTerm.desc(b.at)])).get();
    final byId = {for (final q in content.questions) q.id: q};
    return [for (final r in rows) if (byId[r.questionId] != null) byId[r.questionId]!];
  }

  Future<List<Question>> dueForRevision() async {
    final rows = await (db.select(db.reviews)..where((r) => r.dueDay.isSmallerOrEqualValue(dayIndex(now())))).get();
    final byId = {for (final q in content.questions) q.id: q};
    return [for (final r in rows) if (byId[r.questionId] != null) byId[r.questionId]!];
  }

  Future<Map<int, int>> answeredPerDay() async {
    final rows = await db.select(db.attempts).get();
    final m = <int, int>{};
    for (final r in rows) {
      final d = dayIndex(DateTime.fromMillisecondsSinceEpoch(r.at));
      m[d] = (m[d] ?? 0) + 1;
    }
    return m;
  }

  Future<int> dailyGoal() async => int.tryParse(await db.setting('dailyGoal') ?? '') ?? 20;
  Future<void> setDailyGoal(int g) async {
    await db.setSetting('dailyGoal', '$g');
    revision++;
  }

  Future<ProgressSnapshot> snapshot() async {
    final perDay = await answeredPerDay();
    final today = dayIndex(now());
    final total = perDay.values.fold(0, (a, b) => a + b);
    final last = await (db.select(db.attempts)
          ..where((a) => a.mode.equals('practice'))
          ..orderBy([(a) => OrderingTerm.desc(a.id)])
          ..limit(1))
        .getSingleOrNull();
    var left = 0;
    if (last != null) {
      final done = (await (db.select(db.attempts)..where((a) => a.unitId.equals(last.unitId))).get()).map((a) => a.questionId).toSet();
      left = content.forUnit(last.unitId).where((q) => !done.contains(q.id)).length;
    }
    final rows = await db.select(db.attempts).get();
    final answered = List.filled(7, 0), correct = List.filled(7, 0);
    for (final a in rows) {
      final i = dayIndex(DateTime.fromMillisecondsSinceEpoch(a.at)) - (today - 6);
      if (i < 0 || i > 6) continue;
      answered[i]++;
      if (a.correct) correct[i]++;
    }
    final weak = await weakUnits(max: 1);
    final weakStats = weak.isEmpty ? null : (await unitStats())[weak.first];
    return ProgressSnapshot(
      weekAnswered: total == 0 ? const [] : answered,
      weekCorrect: total == 0 ? const [] : correct,
      weakUnitId: weak.firstOrNull,
      weakRight: weakStats?.correct ?? 0,
      weakTried: weakStats?.attempted ?? 0,
      streak: streak(perDay, today),
      solvedToday: perDay[today] ?? 0,
      solvedTotal: total,
      dailyGoal: await dailyGoal(),
      lastUnitId: left > 0 ? last?.unitId : null,
      leftInLastUnit: left,
      revisionDue: (await dueForRevision()).length,
    );
  }

  Future<Map<String, UnitStats>> unitStats() async {
    final rows = await (db.select(db.attempts)..orderBy([(a) => OrderingTerm.desc(a.id)])).get();
    final diff = {for (final q in content.questions) q.id: q.difficulty};
    final by = <String, List<Attempt>>{};
    for (final r in rows) {
      by.putIfAbsent(r.unitId, () => []).add(r);
    }
    return {
      for (final e in by.entries)
        e.key: UnitStats(
          attempted: e.value.length,
          correct: e.value.where((a) => a.correct).length,
          timeMs: e.value.fold(0, (s, a) => s + a.timeMs),
          level: proficiency([for (final a in e.value) AttemptLite(correct: a.correct, difficulty: diff[a.questionId] ?? 2, timeMs: a.timeMs)]),
        ),
    };
  }

  /// Weak topics (6.6): lowest proficiency among units with at least 5 attempts.
  Future<List<String>> weakUnits({int max = 3}) async {
    final s = await unitStats();
    final eligible = s.entries.where((e) => e.value.attempted >= 5).toList()
      ..sort((a, b) {
        final c = a.value.level.index.compareTo(b.value.level.index);
        return c != 0 ? c : a.value.accuracy.compareTo(b.value.accuracy);
      });
    return [for (final e in eligible.take(max)) e.key];
  }

  Future<Set<String>> attemptedIds() async => (await db.select(db.attempts).get()).map((a) => a.questionId).toSet();

  /// Saves a submitted mock and records each answered question as an attempt, so chapter stats include mock work.
  Future<void> saveMock(MockPaper paper, MockResult r, {required DateTime started}) async {
    final t = now();
    await db.into(db.mockResults).insert(MockResultsCompanion.insert(
        mockId: paper.id, startedAt: started.millisecondsSinceEpoch, finishedAt: t.millisecondsSinceEpoch,
        score: r.score, maxScore: r.maxScore, detail: r.toJson()));
    final qs = paper.questions;
    for (var i = 0; i < qs.length; i++) {
      final a = r.perQuestion[i].answer;
      if (a == null || a.trim().isEmpty) continue;
      await db.into(db.attempts).insert(AttemptsCompanion.insert(
          questionId: qs[i].id, unitId: qs[i].unit, correct: answerIsCorrect(qs[i], a), timeMs: r.perQuestion[i].timeMs,
          at: t.millisecondsSinceEpoch, mode: 'mock', answer: Value(a)));
    }
    revision++;
  }

  /// Submitted mocks, newest first.
  Future<List<MockRecord>> mockHistory() async =>
      (db.select(db.mockResults)..orderBy([(m) => OrderingTerm.desc(m.finishedAt)])).get();

  Future<StatsSummary> stats() async {
    final rows = await db.select(db.attempts).get();
    final per = <int, Map<String, int>>{};
    for (final r in rows) {
      final d = dayIndex(DateTime.fromMillisecondsSinceEpoch(r.at));
      final sub = content.unitById[r.unitId]?.subjectId ?? '';
      final m = per.putIfAbsent(d, () => {});
      m[sub] = (m[sub] ?? 0) + 1;
    }
    return StatsSummary(
      solved: rows.length,
      correct: rows.where((r) => r.correct).length,
      timeMs: rows.fold(0, (a, r) => a + r.timeMs),
      days: per.length,
      perDaySubject: per,
    );
  }

  /// A 10-question "Fix next" set for a weak unit (6.6): unattempted first, then the ones answered wrong.
  Future<List<Question>> fixSet(String unitId, {int n = 10}) async {
    final rows = await (db.select(db.attempts)..where((a) => a.unitId.equals(unitId))).get();
    final wrong = {for (final r in rows) if (!r.correct) r.questionId};
    final done = {for (final r in rows) r.questionId};
    final qs = content.forUnit(unitId);
    return [...qs.where((q) => !done.contains(q.id)), ...qs.where((q) => wrong.contains(q.id)), ...qs.where((q) => done.contains(q.id) && !wrong.contains(q.id))]
        .take(n)
        .toList();
  }
}

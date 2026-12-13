import 'dart:math' as math;

/// Local calendar day index (days since 1970-01-01 in the device's local time).
int dayIndex(DateTime t) => DateTime.utc(t.year, t.month, t.day).millisecondsSinceEpoch ~/ 86400000;

/// ISO week key for a day index (Monday-start weeks).
int weekOf(int day) => (day + 3) ~/ 7; // 1970-01-01 was a Thursday

/// Streak (6.7): a day counts when at least [perDay] questions are answered. One freeze per week bridges one missed day.
/// Today never breaks the streak while it is still in progress.
int streak(Map<int, int> answeredPerDay, int today, {int perDay = 5}) {
  bool counts(int d) => (answeredPerDay[d] ?? 0) >= perDay;
  var n = counts(today) ? 1 : 0;
  final usedFreeze = <int>{};
  var d = today - 1;
  while (true) {
    if (counts(d)) {
      n++;
    } else if (!usedFreeze.contains(weekOf(d)) && counts(d - 1)) {
      usedFreeze.add(weekOf(d)); // freeze: the day is bridged but not counted
    } else {
      break;
    }
    d--;
  }
  return n;
}

/// SM-2 (6.7). Correct answers grade 4, wrong ones 1 (reset).
class Sm2 {
  const Sm2({this.ease = 2.5, this.interval = 0, this.reps = 0});
  final double ease;
  final int interval, reps;

  Sm2 next({required bool correct}) {
    final q = correct ? 4 : 1;
    if (q < 3) return Sm2(ease: math.max(1.3, ease - 0.2), interval: 1, reps: 0);
    final newEase = math.max(1.3, ease + (0.1 - (5 - q) * (0.08 + (5 - q) * 0.02)));
    final newInterval = reps == 0 ? 1 : (reps == 1 ? 6 : (interval * ease).round());
    return Sm2(ease: newEase, interval: newInterval, reps: reps + 1);
  }
}

enum Proficiency { notStarted, beginner, building, strong, examReady }

const proficiencyLabels = {
  Proficiency.notStarted: 'Not started',
  Proficiency.beginner: 'Beginner',
  Proficiency.building: 'Building',
  Proficiency.strong: 'Strong',
  Proficiency.examReady: 'Exam-ready',
};

/// Expected solving time by difficulty, in seconds (JEE Main averages about 2 minutes a question).
const expectedSeconds = {1: 60, 2: 120, 3: 180};

class AttemptLite {
  const AttemptLite({required this.correct, required this.difficulty, required this.timeMs});
  final bool correct;
  final int difficulty, timeMs;
}

/// Proficiency (6.6): accuracy weighted by difficulty over the last 30 attempts, plus speed against expected time.
/// Fewer than 5 attempts: not started.
Proficiency proficiency(List<AttemptLite> recentFirst) {
  final xs = recentFirst.take(30).toList();
  if (xs.length < 5) return Proficiency.notStarted;
  double w = 0, got = 0, speed = 0;
  for (final a in xs) {
    w += a.difficulty;
    if (a.correct) got += a.difficulty;
    final exp = (expectedSeconds[a.difficulty] ?? 120) * 1000;
    speed += (exp / math.max(a.timeMs, 1)).clamp(0.0, 1.5) / 1.5;
  }
  final score = 0.8 * (got / w) + 0.2 * (speed / xs.length);
  if (score >= 0.8) return Proficiency.examReady;
  if (score >= 0.6) return Proficiency.strong;
  if (score >= 0.4) return Proficiency.building;
  return Proficiency.beginner;
}

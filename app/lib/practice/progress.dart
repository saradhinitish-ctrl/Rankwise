/// A read-only view of the learner's progress for one day, computed only from real attempts (6.5).
class ProgressSnapshot {
  const ProgressSnapshot({
    this.streak = 0,
    this.solvedToday = 0,
    this.solvedTotal = 0,
    this.dailyGoal = 20,
    this.lastUnitId,
    this.leftInLastUnit = 0,
    this.revisionDue = 0,
    this.weekAnswered = const [],
    this.weekCorrect = const [],
    this.weakUnitId,
    this.weakRight = 0,
    this.weakTried = 0,
  });

  final int streak, solvedToday, solvedTotal, dailyGoal, leftInLastUnit, revisionDue;
  final String? lastUnitId;

  /// Answered and correct counts for the last seven days, oldest first, today last. Empty on a fresh install.
  final List<int> weekAnswered, weekCorrect;

  /// The weakest chapter with at least 5 attempts (6.6), and its right / tried counts.
  final String? weakUnitId;
  final int weakRight, weakTried;

  /// A fresh install: nothing made up.
  static const fresh = ProgressSnapshot();
}

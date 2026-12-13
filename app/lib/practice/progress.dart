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
  });

  final int streak, solvedToday, solvedTotal, dailyGoal, leftInLastUnit, revisionDue;
  final String? lastUnitId;

  /// A fresh install: nothing made up.
  static const fresh = ProgressSnapshot();
}

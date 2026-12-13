import 'dart:math' as math;

import 'content.dart';

/// Every Check, normal or through the entry gesture, shows its result exactly [checkFloor] after the press, so a
/// PIN attempt (Argon2id work) and an ordinary answer can't be told apart by timing (7.1). The floor must stay above
/// the slowest measured stretch on the target devices (REPORT.md).
const checkFloor = Duration(milliseconds: 1100);

/// Numerical answers: accepted within 1% or 0.01, whichever is larger (answers in the bank are given to 3 figures).
bool numericMatches(String typed, double answer) {
  final v = double.tryParse(typed.trim().replaceAll(',', '').replaceAll('−', '-'));
  if (v == null) return false;
  final tol = (answer.abs() * 0.01).clamp(0.01, double.infinity);
  return (v - answer).abs() <= tol;
}

bool isCorrect(Question q, {int? choice, String? typed}) {
  if (q.isNumerical) return typed != null && q.answer != null && numericMatches(typed, q.answer!);
  return choice != null && q.options != null && choice == q.options!.correct;
}

/// Pads [work] to finish exactly [floor] after [started].
Future<T> paced<T>(Future<T> work, {required DateTime started, Duration floor = checkFloor, DateTime Function()? clock}) async {
  final r = await work;
  final elapsed = (clock ?? DateTime.now)().difference(started);
  if (elapsed < floor) await Future<void>.delayed(floor - elapsed);
  return r;
}

/// Plain decimal, never exponent notation: whole numbers from 100 up, one decimal from 10, three significant figures below.
String formatAnswer(double v) {
  String trim(String x) => x.contains('.') ? x.replaceFirst(RegExp(r'\.?0+$'), '') : x;
  final a = v.abs();
  if (a == 0) return '0';
  if (a >= 100) return v.round().toString();
  if (a >= 10) return trim(v.toStringAsFixed(1));
  if (a >= 1) return trim(v.toStringAsFixed(2));
  final zeros = (-math.log(a) / math.ln10).floor();
  return trim(v.toStringAsFixed((zeros + 3).clamp(3, 12)));
}

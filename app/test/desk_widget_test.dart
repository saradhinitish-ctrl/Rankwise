// The Android home-screen widget's background decision and saved state.
import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/practice/desk_widget.dart';

void main() {
  test('my turn: a line of theirs newer than the mark and than my last read anywhere', () {
    final w = [(key: '-Nb1', t: 1000), (key: '-Nb2', t: 2000)];
    expect(turnFrom(waiting: w, mark: null, readAt: 0), isTrue);
    expect(turnFrom(waiting: w, mark: '-Nb2', readAt: 0), isFalse, reason: 'already dealt with');
    expect(turnFrom(waiting: w, mark: '-Nb1', readAt: 0), isTrue);
    expect(turnFrom(waiting: w, mark: null, readAt: 2500), isFalse, reason: 'read on another of my devices since');
    expect(turnFrom(waiting: w, mark: null, readAt: 1500), isTrue);
    expect(turnFrom(waiting: const [], mark: null, readAt: 0), isFalse);
  });

  test('state round-trips, and today\'s count starts again on a new day', () {
    final s = DeskWidgetState(exam: DateTime(2028, 1, 20), done: 12, goal: 20, streak: 21, day: '2026-12-15', mark: '-Nc1');
    final r = DeskWidgetState.fromJson(Uri.decodeComponent(Uri.encodeComponent(_json(s))))!;
    expect((r.done, r.goal, r.streak, r.mark, r.exam), (12, 20, 21, '-Nc1', DateTime(2028, 1, 20)));
    expect(r.face(DateTime(2026, 12, 15, 20), turn: false).done, 12);
    expect(r.face(DateTime(2026, 12, 16, 8), turn: true).done, 0);
    expect(r.face(DateTime(2026, 12, 16, 8), turn: true).turn, isTrue);
    expect(DeskWidgetState.fromJson('nonsense'), isNull);
  });
}

String _json(DeskWidgetState s) {
  final m = s.toJson();
  return '{${m.entries.map((e) => '"${e.key}":${e.value is String ? '"${e.value}"' : e.value}').join(',')}}';
}

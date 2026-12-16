// The Mac desk card: a JEE countdown whose full stop turns green when it's my turn (Kira's request, 15 Dec).
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/practice/desk_card.dart';
import 'package:rankwise/practice/progress.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  DeskTurn turnWith(Map<String, String> s) => DeskTurn(load: () async => s['m'], save: (m) async => s['m'] = m);

  group('turn mark', () {
    test('a new line lights it; opening here clears it; lines seen while open never light it', () async {
      final s = <String, String>{};
      final t = turnWith(s);
      expect(t.lit.value, isFalse);
      await t.fresh(['-Na1']);
      expect(t.lit.value, isTrue);
      t.privateOpen = true;
      await Future<void>.delayed(Duration.zero);
      expect(t.lit.value, isFalse);
      expect(s['m'], '-Na1');
      await t.fresh(['-Na2']); // arrives while I'm reading
      expect(t.lit.value, isFalse);
      expect(s['m'], '-Na2');
      t.privateOpen = false;
      await t.fresh(['-Na3', '-Na4']);
      expect(t.lit.value, isTrue);
    });

    test('read on another device clears it and remembers how far', () async {
      final s = <String, String>{};
      final t = turnWith(s);
      await t.fresh(['-Nb1', '-Nb2']);
      await t.clear();
      expect(t.lit.value, isFalse);
      expect(s['m'], '-Nb2');
    });

    test('after a relaunch, lines still waiting in the mailbox stay dark; newer ones light it', () async {
      final s = <String, String>{'m': '-Nc5'};
      final t = turnWith(s);
      await t.fresh(['-Nc3', '-Nc5']);
      expect(t.lit.value, isFalse);
      await t.fresh(['-Nc6']);
      expect(t.lit.value, isTrue);
    });

    test('a fresh install with lines waiting lights it', () async {
      final t = turnWith({});
      await t.fresh(['-Nd1']);
      expect(t.lit.value, isTrue);
    });
  });

  group('face', () {
    const p = ProgressSnapshot(streak: 21, solvedToday: 12, dailyGoal: 20);
    test('a far exam reads at a glance: months, then weeks, then days to go', () {
      final exam = DateTime(2028, 1, 20);
      final f = DeskFace.build(on: true, exam: exam, now: DateTime(2026, 12, 15, 14), p: p, turn: false);
      expect(f.label, 'JEE MAIN 2028 · SESSION 1');
      expect((f.figure, f.unit), ('13', ' months to go'));
      String at(DateTime now) {
        final g = DeskFace.build(on: true, exam: exam, now: now, p: p, turn: false);
        return '${g.figure}${g.unit}';
      }
      expect(at(DateTime(2027, 12, 21)), '4 weeks to go'); // 30 days
      expect(at(DateTime(2027, 10, 1)), '3 months to go');
      expect(at(DateTime(2027, 12, 1)), '7 weeks to go');
      expect(at(DateTime(2028, 1, 5)), '15 days to go');
      expect(at(DateTime(2028, 1, 19)), '1 day to go');
      expect(at(DateTime(2028, 1, 20)), 'Exam day');
    });

    test('counts calendar days to the exam and labels the session', () {
      final exam = DateTime(2027, 1, 22);
      expect(DeskFace.daysTo(exam, DateTime(2026, 12, 15, 23, 59)), 38);
      expect(DeskFace.daysTo(exam, DateTime(2026, 12, 16, 0, 1)), 37);
      final f = DeskFace.build(on: true, exam: exam, now: DateTime(2026, 12, 15, 14), p: p, turn: false);
      expect(f.label, 'JEE MAIN 2027 · SESSION 1');
      expect((f.figure, f.unit), ('5', ' weeks to go'));
      expect((f.done, f.goal, f.streak), (12, 20, 21));
      expect(DeskFace.labelFor(DateTime(2027, 4, 2)), 'JEE MAIN 2027 · SESSION 2');
      expect(DeskFace.labelFor(DateTime(2027, 9, 2)), 'JEE MAIN 2027');
      expect(DeskFace.build(on: true, exam: exam, now: DateTime(2027, 1, 21), p: p, turn: false).unit, ' day to go');
      expect(DeskFace.build(on: true, exam: exam, now: DateTime(2027, 1, 22), p: p, turn: false).figure, 'Exam day');
    });

    test('carries nothing but study figures and the turn flag', () {
      final m = DeskFace.build(on: true, exam: DateTime(2027, 1, 22), now: DateTime(2026, 12, 15), p: p, turn: true).toMap();
      // The tap-through extras are study figures too: the count in other units, the exam date, a formula.
      expect(m.keys.toSet(),
          {'on', 'label', 'figure', 'unit', 'done', 'goal', 'streak', 'turn', 'counts', 'examDay', 'days', 'formula', 'formulaText', 'formulaSubject'});
      expect(m['counts'], '5| weeks to go\n38| days to go');
      expect(m['examDay'], 'Fri, 22 Jan 2027');
      expect(DeskFormulas.all.map((f) => f.$1), contains(m['formulaText']));
      expect(m['turn'], isTrue);
    });

    test('exam date setting round-trips and defaults to JEE Main 2028 Session 1', () {
      expect(DeskSettings.examFrom(null), DateTime(2028, 1, 20));
      expect(DeskSettings.examFrom('garbage'), DateTime(2028, 1, 20));
      expect(DeskSettings.examFrom(DeskSettings.examText(DateTime(2027, 4, 2))), DateTime(2027, 4, 2));
    });
  });

  test('the card is redrawn when the turn changes, and only when something changed', () async {
    const ch = MethodChannel('test/desk');
    final sent = <Map>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(ch, (call) async {
      if (call.method == 'show') sent.add(call.arguments as Map);
      return null;
    });
    final t = turnWith({});
    final card = DeskCard(
        turn: t,
        channel: ch,
        face: (turn) async => DeskFace.build(on: true, exam: DateTime(2027, 1, 22), now: DateTime(2026, 12, 15), p: const ProgressSnapshot(), turn: turn));
    card.start();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(sent, hasLength(1));
    expect(sent.last['turn'], isFalse);
    await card.push();
    expect(sent, hasLength(1), reason: 'nothing changed');
    await t.fresh(['-Ne1']);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(sent, hasLength(2));
    expect(sent.last['turn'], isTrue);
    await t.clear();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(sent.last['turn'], isFalse);
    card.stop();
  });

  test('Quit with the card on: the Mac asks Dart to lock the private area', () async {
    const ch = MethodChannel('test/desk2');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(ch, (call) async => null);
    var quits = 0, opens = 0;
    final card = DeskCard(
        turn: turnWith({}),
        channel: ch,
        onQuit: () => quits++,
        onOpen: () => opens++,
        face: (turn) async => DeskFace.build(on: true, exam: DateTime(2027, 1, 22), now: DateTime(2026, 12, 15), p: const ProgressSnapshot(), turn: turn));
    card.start();
    final codec = const StandardMethodCodec();
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    await messenger.handlePlatformMessage('test/desk2', codec.encodeMethodCall(const MethodCall('quit')), (_) {});
    await messenger.handlePlatformMessage('test/desk2', codec.encodeMethodCall(const MethodCall('open')), (_) {});
    expect((quits, opens), (1, 1));
    card.stop();
  });
}

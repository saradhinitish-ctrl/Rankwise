// Needs the Firebase emulators (auth + database).
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/margin/desk_session.dart';
import 'package:rankwise/sync/signals.dart' show Presence;
import 'package:rankwise/sync/firebase_config.dart';

final emulator = Platform.environment['FIREBASE_DATABASE_EMULATOR_HOST'] != null;

Future<void> until(bool Function() ok, {Duration limit = const Duration(seconds: 60), String what = 'condition'}) async {
  final end = DateTime.now().add(limit);
  while (!ok()) {
    if (DateTime.now().isAfter(end)) throw TimeoutException('timed out waiting for $what');
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
}

void main() {
  test('the invite code is still shown after the inviting app is closed and opened, and the pair opens when it is typed', () async {
    final tmp = await Directory.systemTemp.createTemp('desk');
    final key = Uint8List.fromList(List.generate(32, (i) => i * 7));
    DeskSession make(String name) => DeskSession(dir: Directory('${tmp.path}/$name'), key: key, config: FirebaseConfig.emulator(), deviceName: name);
    final a = make('a');
    await a.open();
    await a.invite();
    final code = a.code!;
    a.dispose();
    final a2 = make('a');
    await a2.open();
    expect(a2.step, DeskStep.waiting);
    expect(a2.code, code);
    final b = make('b');
    await b.open();
    await b.join(code);
    await until(() => a2.step == DeskStep.ready && b.step == DeskStep.ready && a2.thread != null && b.thread != null, what: 'paired after a restart');
    b.thread!.send('hi');
    await until(() => a2.thread!.lines.length == 1, what: 'first words arrive');
    a2.dispose();
    b.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }, skip: emulator ? null : 'needs Firebase emulators', timeout: const Timeout(Duration(minutes: 3)));

  test('an inviting device that lost its code keeps waiting, makes no new code, and the original code still opens the pair', () async {
    final tmp = await Directory.systemTemp.createTemp('desk');
    final key = Uint8List.fromList(List.generate(32, (i) => i * 7));
    DeskSession make(String name) => DeskSession(dir: Directory('${tmp.path}/$name'), key: key, config: FirebaseConfig.emulator(), deviceName: name);
    final a = make('a');
    await a.open();
    await a.invite();
    final original = a.code!;
    a.dispose();
    File('${tmp.path}/a/c.bin').deleteSync(); // as left by a build from before the code was kept
    final a2 = make('a');
    await a2.open();
    expect(a2.step, DeskStep.waiting);
    await until(() => a2.starter == true, what: 'knows it started the pair');
    expect(a2.code, isNull, reason: 'no fresh code is made');
    final b = make('b');
    await b.open();
    await b.join(original);
    expect(b.starter, isFalse);
    await until(() => a2.step == DeskStep.ready && b.step == DeskStep.ready && a2.thread != null && b.thread != null, what: 'paired with the original code');
    a2.dispose();
    b.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }, skip: emulator ? null : 'needs Firebase emulators', timeout: const Timeout(Duration(minutes: 3)));

  test('my own second device can join while the other person has not, and the pair still opens for all three', () async {
    final tmp = await Directory.systemTemp.createTemp('desk');
    final key = Uint8List.fromList(List.generate(32, (i) => i * 7));
    DeskSession make(String name) => DeskSession(dir: Directory('${tmp.path}/$name'), key: key, config: FirebaseConfig.emulator(), deviceName: name);
    final a = make('a'), c = make('c'), b = make('b');
    await a.open();
    await a.invite();
    final theirs = a.code!;
    final mine = await a.linkCode();
    expect(mine, isNotNull);
    expect(a.step, DeskStep.waiting, reason: 'still waiting for the other person');
    await c.open();
    await c.linkThis(mine!);
    expect(c.step, DeskStep.waiting, reason: 'my second device shows no conversation until the other person is in');
    expect(c.thread, isNull);
    await b.open();
    await b.join(theirs);
    await until(() => a.step == DeskStep.ready && b.step == DeskStep.ready && c.step == DeskStep.ready && a.thread != null && b.thread != null && c.thread != null, what: 'the pair opens on all three');
    await c.refreshMembers();
    expect(c.members.length, 3);
    b.thread!.send('hello to both of your devices');
    await until(() => a.thread!.lines.length == 1, what: 'first device gets it');
    await until(() => c.thread!.lines.length == 1, what: 'second device gets it');

    // Keepsakes over the real relay and rules (Kira, 15 Dec): the lamp, a pulse, a highlight, a sealed note.
    await b.presence!.look();
    await until(() => b.presence!.theirs.value == Presence.inChat, what: 'the lamp lights for the other person');
    await a.presence!.look();
    await until(() => a.presence!.theirs.value == Presence.inChat, what: 'and the other way');
    b.keepsakes!.pulse();
    await until(() => a.keepsakes!.pulsesWaiting == 1 && c.keepsakes!.pulsesWaiting == 1, what: 'a pulse reaches both devices');
    a.keepsakes!.highlight(a.thread!.lines.single.id, true);
    await until(() => b.keepsakes!.highlights.length == 1 && c.keepsakes!.highlights.length == 1, what: 'a highlight reaches all');
    final note = await a.keepsakes!.write(title: 'Open when', text: 'inside', openAt: DateTime.now().add(const Duration(days: 2)));
    await until(() => b.keepsakes!.letter(note.id) != null && c.keepsakes!.letter(note.id)?.text == 'inside', what: 'sealed note lands; my device can read it');
    await Future<void>.delayed(const Duration(seconds: 2));
    expect(b.keepsakes!.letter(note.id)!.key, isNull, reason: 'the reader holds no key before the day');
    expect(b.keepsakes!.letter(note.id)!.text, isNull);
    c.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 600));
    await b.presence!.look();
    expect(b.presence!.theirs.value, Presence.inChat, reason: 'their other device is still open');
    a.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 600));
    await b.presence!.look();
    expect(b.presence!.theirs.value, Presence.offline, reason: 'closing writes offline at once');
    for (final d in [b]) {
      d.dispose();
    }
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }, skip: emulator ? null : 'needs Firebase emulators', timeout: const Timeout(Duration(minutes: 3)));

  test('pairing waits when they typed my own-device code; the pair keeps waiting; marking it from my phone switches it to the other person, no code, and the pair opens', () async {
    final tmp = await Directory.systemTemp.createTemp('desk');
    final key = Uint8List.fromList(List.generate(32, (i) => i * 7));
    DeskSession make(String name) => DeskSession(dir: Directory('${tmp.path}/$name'), key: key, config: FirebaseConfig.emulator(), deviceName: name);
    final a = make('a'), b = make('b');
    await a.open();
    await a.invite();
    // Kira's own phone, linked from the Mac.
    final kp = make('kp');
    await kp.open();
    await kp.linkThis((await a.linkCode())!);
    final mine = await a.linkCode();
    // The other person types the "Link another of my devices" code with "This is my device" ticked.
    await b.open();
    await b.linkThis(mine!);
    expect(b.step, DeskStep.waiting);
    await Future<void>.delayed(const Duration(seconds: 4));
    expect(a.step, DeskStep.waiting, reason: 'no one is in as the other person yet');
    // The fix in one update: on my phone, long press Waiting > "The phone added … is theirs". No code, nothing on their side.
    await until(() => kp.otherOwn.length == 2, what: 'my phone lists my Mac and the wrong phone');
    final wrong = kp.otherOwn.singleWhere((m) => m.uid == b.state!.uid);
    await kp.markTheirs(wrong);
    expect(kp.error, isNull);
    expect(kp.marked, {wrong.uid});
    // Reopening the notes still says "sent" (Kira, 16 Dec: the option looked like it had failed).
    final kpAgain = make('kp');
    await kpAgain.open();
    expect(kpAgain.marked, {wrong.uid});
    kpAgain.dispose();
    // Their phone switches by itself on its next look: no code, no tap.
    await until(() => b.step == DeskStep.ready, what: 'their phone switches sides');
    expect(b.error, isNull);
    await until(() => a.step == DeskStep.ready && kp.step == DeskStep.ready && b.step == DeskStep.ready && a.thread != null && kp.thread != null && b.thread != null,
        what: 'the same phone now opens as the other person, on both of my devices');
    await a.refreshMembers();
    expect(a.members.length, 3, reason: 'my Mac, my phone, their phone; the wrong entry is gone');
    expect(a.members.where((m) => m.rootId != a.myRootId).length, 1);
    b.thread!.send('hello');
    await until(() => a.thread!.lines.length == 1 && kp.thread!.lines.length == 1, what: 'their words reach both of my devices');
    // And the other way: my replies, from either of my devices, reach them; their reply reaches both of mine.
    a.thread!.send('from my Mac');
    await until(() => b.thread!.lines.length == 2, what: 'my Mac message reaches them');
    kp.thread!.send('from my phone');
    await until(() => b.thread!.lines.length == 3, what: 'my phone message reaches them');
    b.thread!.send('and back');
    await until(() => a.thread!.lines.length == 4 && kp.thread!.lines.length == 4, what: 'their reply reaches both of mine');
    expect([for (final l in b.thread!.lines) l.text], containsAll(['hello', 'from my Mac', 'from my phone']));
    kp.dispose();
    b.dispose();
    for (final d in [a]) {
      d.dispose();
    }
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }, skip: emulator ? null : 'needs Firebase emulators', timeout: const Timeout(Duration(minutes: 3)));

  test('a device stuck in a pair it started alone types the code and joins; an own-device code needs no tick (Kira, 16 Dec)', () async {
    final tmp = await Directory.systemTemp.createTemp('desk');
    final key = Uint8List.fromList(List.generate(32, (i) => i * 7));
    DeskSession make(String name) => DeskSession(dir: Directory('${tmp.path}/$name'), key: key, config: FirebaseConfig.emulator(), deviceName: name);
    final a = make('a');
    await a.open();
    await a.invite();
    final theirs = a.code!;
    expect(a.lonely, isFalse, reason: 'a chosen start shows its code');
    // The other person pressed Continue on the PIN screen of an older build: their own empty pair, no marker.
    final b = make('b');
    await b.open();
    await b.invite();
    b.dispose();
    File('${tmp.path}/b/st.bin').deleteSync();
    final b2 = make('b');
    await b2.open();
    await until(() => b2.lonely, what: 'the stray pair is seen as lonely');
    await b2.enter(theirs);
    expect(b2.error, isNull);
    await until(() => a.step == DeskStep.ready && b2.step == DeskStep.ready && a.thread != null && b2.thread != null, what: 'typing the code joins the real pair');
    expect(b2.state!.pid, a.state!.pid);
    // My own new device: the own-device code is recognised without ticking anything.
    final c = make('c');
    await c.open();
    await c.enter((await a.linkCode())!);
    expect(c.error, isNull);
    await until(() => c.step == DeskStep.ready && c.thread != null, what: 'own device links');
    expect(c.myRootId, a.myRootId);
    for (final d in [a, b2, c]) {
      d.dispose();
    }
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }, skip: emulator ? null : 'needs Firebase emulators', timeout: const Timeout(Duration(minutes: 3)));

  test('an unknown extra device of mine can be removed while waiting, and its last seen shows (Kira, 16 Dec)', () async {
    final tmp = await Directory.systemTemp.createTemp('desk');
    final key = Uint8List.fromList(List.generate(32, (i) => i * 7));
    DeskSession make(String name) => DeskSession(dir: Directory('${tmp.path}/$name'), key: key, config: FirebaseConfig.emulator(), deviceName: name, platform: 'android');
    final a = make('a'), x = make('x');
    await a.open();
    await a.invite();
    await x.open();
    await x.linkThis((await a.linkCode())!);
    await until(() => a.otherOwn.length == 1, what: 'the extra device is listed');
    final m = a.otherOwn.single;
    expect(m.lastActive, isNotNull, reason: 'its last seen is known');
    await a.removeOwn(m);
    expect(a.error, isNull);
    expect(a.otherOwn, isEmpty);
    await a.refreshMembers();
    await until(() => a.otherOwn.isEmpty, what: 'still gone after reading the server');
    expect(await x.pairing!.stillMember(x.state!), isFalse, reason: 'it can read nothing of the pair any more');
    a.dispose();
    x.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }, skip: emulator ? null : 'needs Firebase emulators', timeout: const Timeout(Duration(minutes: 3)));

  test('two sessions pair step by step, talk, survive a restart, and the sealed files hold no plain text', () async {
    final tmp = await Directory.systemTemp.createTemp('desk');
    final key = Uint8List.fromList(List.generate(32, (i) => i * 7));
    DeskSession make(String name) => DeskSession(dir: Directory('${tmp.path}/$name'), key: key, config: FirebaseConfig.emulator(), deviceName: name);
    final a = make('a'), b = make('b');
    await a.open();
    await b.open();
    expect(a.step, DeskStep.welcome);

    await a.invite();
    expect(a.step, DeskStep.waiting);
    expect(a.code, isNotNull);
    await b.join(a.code!);
    await until(() => a.step == DeskStep.ready && b.step == DeskStep.ready && a.thread != null && b.thread != null,
        what: 'both straight in once the code is typed: no compare, agree or word-list screens');
    expect(a.safety!.digits, b.safety!.digits);
    expect(a.code, isNull);
    expect(await a.pairing!.bothConsented(a.state!), isTrue, reason: 'consent is still recorded for both');
    expect((await a.phrase()).length, 12);
    expect(a.thread, isNotNull);

    a.thread!.send('first words, private');
    await until(() => b.thread!.lines.length == 1, what: 'delivery');
    expect(b.thread!.lines.single.mine, isFalse);
    expect(b.thread!.lines.single.text, 'first words, private');
    await Future<void>.delayed(const Duration(milliseconds: 400));

    // Restart: everything comes back from the sealed files.
    a.dispose();
    final a2 = make('a');
    await a2.open();
    expect(a2.step, DeskStep.ready);
    await until(() => a2.thread!.lines.length == 1, what: 'restored history');
    b.thread!.send('reply');
    await until(() => a2.thread!.lines.length == 2, what: 'delivery after restart');

    for (final f in Directory('${tmp.path}/a').listSync().whereType<File>()) {
      final bytes = f.readAsBytesSync();
      expect(String.fromCharCodes(bytes).contains('first words'), isFalse, reason: '${f.path} is sealed');
      expect(String.fromCharCodes(bytes).contains(a2.state!.pid), isFalse);
    }
    a2.dispose();
    b.dispose();
    await tmp.delete(recursive: true);
  }, skip: emulator ? null : 'needs Firebase emulators', timeout: const Timeout(Duration(minutes: 3)));
}

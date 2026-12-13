// Needs the Firebase emulators (auth + database).
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/margin/desk_session.dart';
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
    await until(() => a.step == DeskStep.safety && b.step == DeskStep.safety, what: 'both at the safety code');
    expect(a.safety!.digits, b.safety!.digits);

    a.confirmSafety();
    b.confirmSafety();
    await a.agree();
    expect(a.step, DeskStep.consent, reason: 'waits for the other person to agree');
    await b.agree();
    await until(() => a.step == DeskStep.phrase && b.step == DeskStep.phrase, what: 'both past consent');
    expect((await a.phrase()).length, 12);
    await a.phraseWritten();
    await b.phraseWritten();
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

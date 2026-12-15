// Needs the Firebase emulators (auth + database). Lost device (kill switch): from my Mac, hold or erase my lost
// phone. Only that phone's copy is affected; every other device keeps its whole history.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/margin/desk_session.dart';
import 'package:rankwise/sync/auth.dart';
import 'package:rankwise/sync/firebase_config.dart';
import 'package:rankwise/sync/lost_device.dart';
import 'package:rankwise/sync/rtdb.dart';
import 'package:rankwise/sync/watch.dart';
import 'package:rankwise/vault/stores.dart';

final emulator = Platform.environment['FIREBASE_DATABASE_EMULATOR_HOST'] != null;

class MemSecure implements SecureStore {
  final m = <String, Uint8List>{};
  @override
  Future<void> delete(String key) async => m.remove(key);
  @override
  Future<Uint8List?> read(String key) async => m[key];
  @override
  Future<void> write(String key, List<int> value) async => m[key] = Uint8List.fromList(value);
}

Future<void> until(bool Function() ok, {Duration limit = const Duration(seconds: 60), String what = 'condition'}) async {
  final end = DateTime.now().add(limit);
  while (!ok()) {
    if (DateTime.now().isAfter(end)) throw TimeoutException('timed out waiting for $what');
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
}

void main() {
  test('lost device: hold and release from my Mac, a hold from the other person is ignored, erase reaches the locked '
      'phone, and no other device loses a line', () async {
    final tmp = await Directory.systemTemp.createTemp('lost');
    final key = Uint8List.fromList(List.generate(32, (i) => i * 5));
    final stores = <String, MemSecure>{};
    DeskSession make(String name, String platform) => DeskSession(
        dir: Directory('${tmp.path}/$name'), key: key, config: FirebaseConfig.emulator(), deviceName: name, platform: platform,
        secure: stores.putIfAbsent(name, MemSecure.new), cueChoices: const ["Kirchhoff's laws"]);
    final a = make('a', 'macos'), b = make('b', 'macos');
    await a.open();
    await b.open();
    await a.invite();
    await b.join(a.code!);
    await until(() => a.step == DeskStep.ready && b.step == DeskStep.ready && a.thread != null && b.thread != null, what: 'paired');

    // a links a phone of its own; it gets the history.
    a.thread!.send('first');
    b.thread!.send('second');
    await until(() => a.thread!.lines.length == 2 && b.thread!.lines.length == 2, what: 'two lines');
    final code = await a.linkCode();
    final a2 = make('a2', 'android');
    await a2.open();
    await a2.linkThis(code!);
    await until(() => a2.step == DeskStep.ready && a2.thread != null, what: 'a2 linked');
    await a.refreshMembers();
    await b.refreshMembers();
    await a2.setPingSettings(cue: "Kirchhoff's laws");
    await until(() => a2.watch != null, what: 'a2 watch record');
    final rec = WatchRecord.decode(await stores['a2']!.read(WatchRecord.storeKey))!;
    expect(rec.rootId, isNotNull);

    // The phone is lost while locked: only its watch runs.
    a2.dispose();
    final auth = FirebaseAuthClient(FirebaseConfig.emulator())..restore(uid: rec.uid, refreshToken: rec.refreshToken);
    final db = Rtdb(FirebaseConfig.emulator(), auth);
    var hold = HoldState.free;
    final check = LostDeviceCheck(db: db, pid: rec.pid, uid: rec.uid, rootId: rec.rootId!, read: () async => hold, write: (h) async => hold = h);
    var unlinked = 0;
    final w = MailboxWatch(db: db, record: rec, onArrival: (_) {}, onReadElsewhere: () {}, onUnlinked: () => unlinked++,
        onSignals: (box) => unawaited(check.apply(box)), memberCheckEvery: const Duration(seconds: 2))
      ..start();
    await until(() => w.started, what: 'watch connected');
    await Future<void>.delayed(const Duration(seconds: 3));
    expect(unlinked, 0, reason: 'still linked: nothing is erased');

    final phone = a.members.firstWhere((m) => m.uid == rec.uid);
    final theirMac = b.members.firstWhere((m) => m.uid == a.state!.uid);

    // The other person cannot hold my devices: the UI never offers it, and a signed command from them is ignored.
    await b.hold(phone, true);
    expect(b.held, isEmpty);
    final bKeys = await b.state!.keys();
    await sendHold(Rtdb(FirebaseConfig.emulator(), FirebaseAuthClient(FirebaseConfig.emulator())..restore(uid: b.state!.uid, refreshToken: (await _token(stores['b']!))!)),
        bKeys, pid: rec.pid, myUid: b.state!.uid, targetUid: rec.uid, on: true);
    await Future<void>.delayed(const Duration(seconds: 3));
    expect(hold.on, isFalse);
    // And I cannot hold the other person's Mac from mine.
    await a.hold(theirMac, true);
    expect(a.held, isEmpty);

    // From my Mac: hold.
    await a.hold(phone, true);
    expect(a.held, {phone.uid});
    await until(() => hold.on, what: 'held');
    // The box is cleared after reading.
    await Future<void>.delayed(const Duration(seconds: 2));
    expect(await db.get('p/${rec.pid}/s/${rec.uid}'), isNull);

    // Release.
    await a.hold(phone, false);
    await until(() => !hold.on, what: 'released');
    expect(a.held, isEmpty);

    // Erase: the locked phone notices without anyone typing a PIN.
    await a.unlink(phone.uid);
    await until(() => unlinked == 1, what: 'erase reaches the locked phone');

    // Every other device keeps its whole history.
    expect([for (final l in a.thread!.lines) l.text], ['first', 'second']);
    expect([for (final l in b.thread!.lines) l.text], ['first', 'second']);
    a.thread!.send('third');
    await until(() => b.thread!.lines.length == 3, what: 'the pair carries on');

    await w.stop();
    db.close();
    auth.close();
    a.dispose();
    b.dispose();
    await tmp.delete(recursive: true);
  }, skip: emulator ? null : 'needs Firebase emulators', timeout: const Timeout(Duration(minutes: 3)));
}

Future<String?> _token(MemSecure s) async {
  final r = WatchRecord.decode(await s.read(WatchRecord.storeKey));
  return r?.refreshToken;
}

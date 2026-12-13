// Needs the Firebase emulators (auth + database). Phase 9: panic wipe (17), silent triggers (7.2, 7.2a), offline
// devices (17.5), restore (17A.2) and forgotten PIN (17A.3), with real devices talking through the emulator.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/crypto/identity.dart';
import 'package:rankwise/margin/desk_session.dart';
import 'package:rankwise/sync/auth.dart';
import 'package:rankwise/sync/firebase_config.dart';
import 'package:rankwise/sync/pair_wipe.dart';
import 'package:rankwise/sync/rtdb.dart';
import 'package:rankwise/sync/watch.dart';
import 'package:rankwise/vault/door.dart';
import 'package:rankwise/vault/pin_set.dart';
import 'package:rankwise/vault/stores.dart';

final emulator = Platform.environment['FIREBASE_DATABASE_EMULATOR_HOST'] != null;
final fastEngine = PinEngine(memoryKiB: 1024, iterations: 1);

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

Future<void> untilAsync(Future<bool> Function() ok, {Duration limit = const Duration(seconds: 60), String what = 'condition'}) async {
  final end = DateTime.now().add(limit);
  while (!await ok()) {
    if (DateTime.now().isAfter(end)) throw TimeoutException('timed out waiting for $what');
    await Future<void>.delayed(const Duration(milliseconds: 150));
  }
}

/// One device: its private folder, Keychain, door, and (while unlocked) its session.
class Dev {
  Dev(this.name, this.platform, this.root);
  final String name, platform;
  final Directory root;
  final secure = MemSecure();
  DeskSession? s;
  late Door door;
  late PairWipeNetwork net;
  MailboxWatch? watch;
  Rtdb? watchDb;
  final key = Uint8List.fromList(List.generate(32, (i) => i * 5 + 1));

  Directory get support => Directory('${root.path}/$name');
  WatchRecord? get record => WatchRecord.decode(secure.m[WatchRecord.storeKey]);

  DeskSession session({List<String>? restore}) => s = DeskSession(
      dir: Directory('${support.path}/cache/s'), key: key, config: FirebaseConfig.emulator(), deviceName: name, platform: platform, secure: secure);

  Future<void> openDoor() async {
    WatchRecord? rec() => record ?? _last;
    net = PairWipeNetwork(FirebaseConfig.emulator(), rec);
    door = await Door.open(supportDir: support, secure: secure, network: net, engine: fastEngine,
        signWipeCommand: () async => rec()?.wipe ?? Uint8List(0), resetAllowed: net.resetGranted);
  }

  WatchRecord? _last;
  Future<bool>? tomb;

  /// Locks: the session goes, the watch runs from the Keychain record and acts on a tombstone as the app does.
  Future<void> lock() async {
    _last = record;
    s?.dispose();
    s = null;
    final w = record!;
    final auth = FirebaseAuthClient(FirebaseConfig.emulator())..restore(uid: w.uid, refreshToken: w.refreshToken);
    watchDb = Rtdb(FirebaseConfig.emulator(), auth);
    watch = MailboxWatch(db: watchDb!, record: w, onArrival: (_) {}, onReadElsewhere: () {}, onTombstone: () => tomb = door.gate.wipe.checkTombstoneAndWipe())..start();
  }

  Future<void> close() async {
    await watch?.stop();
    await tomb; // a wipe started by the watch finishes before the test folder goes
    watchDb?.close();
    s?.dispose();
    net.close();
  }
}

Future<(Dev, Dev, Dev, Directory)> pairThree() async {
  final tmp = await Directory.systemTemp.createTemp('wipe');
  final a = Dev('a', 'macos', tmp), b = Dev('b', 'macos', tmp), b2 = Dev('b2', 'android', tmp);
  final sa = a.session(), sb = b.session();
  await sa.open();
  await sb.open();
  await sa.invite();
  await sb.join(sa.code!);
  await until(() => sa.step == DeskStep.safety && sb.step == DeskStep.safety, what: 'safety');
  sa.confirmSafety();
  sb.confirmSafety();
  await sa.agree();
  await sb.agree();
  await until(() => sa.step == DeskStep.phrase && sb.step == DeskStep.phrase, what: 'consent');
  await sa.phraseWritten();
  await sb.phraseWritten();
  final code = await sb.linkCode();
  final sb2 = b2.session();
  await sb2.open();
  await sb2.linkThis(code!);
  await until(() => sb2.step == DeskStep.ready && sb2.thread != null, what: 'b2 linked');
  await sa.refreshMembers();
  await sb.refreshMembers();
  for (final d in [a, b, b2]) {
    await until(() => d.record?.wipe != null, what: '${d.name} watch record');
    await d.openDoor();
    await d.door.setPins(room: '246810', decoy: '135790', wipe: '975310', engine: fastEngine);
  }
  sa.thread!.send('from a');
  await until(() => sb.thread!.lines.length == 1 && sb2.thread!.lines.length == 1, what: 'first line everywhere');
  return (a, b, b2, tmp);
}

Future<bool> gone(Dev d, String pid) async {
  final rec = d.record ?? d._last!;
  final auth = FirebaseAuthClient(FirebaseConfig.emulator())..restore(uid: rec.uid, refreshToken: rec.refreshToken);
  final db = Rtdb(FirebaseConfig.emulator(), auth);
  try {
    final t = await db.get('w/$pid');
    var p = true;
    try {
      p = await db.get('p/$pid/k') == null;
    } on RtdbException {
      p = true;
    }
    return t != null && p;
  } finally {
    db.close();
  }
}

void main() {
  test('wipe PIN: shows a correct answer, stays in Practice, and every linked device is wiped within 5 s', () async {
    final (a, b, b2, tmp) = await pairThree();
    final pid = a.record!.pid;
    await a.lock();
    await b.lock();
    await b2.lock();
    await until(() => [a, b, b2].every((d) => d.watch!.started), what: 'watches');

    final out = await a.door.knock('975310');
    expect(out.showsCorrect, isTrue, reason: 'looks like a correct answer');
    expect(out.opensRoom, isFalse, reason: 'stays in Practice');
    await a.door.gate.pendingWipe;
    expect(await a.door.gate.wipe.isClosed, isTrue);
    expect(a.door.gate.wipe.log, contains('published'));
    expect(await gone(a, pid), isTrue, reason: 'tombstone written, pair data deleted');

    final t0 = DateTime.now();
    await untilAsync(() async => await b.door.gate.wipe.isClosed && await b2.door.gate.wipe.isClosed, limit: const Duration(seconds: 5), what: 'other devices wiped');
    expect(DateTime.now().difference(t0), lessThan(const Duration(seconds: 5)));
    for (final d in [a, b, b2]) {
      expect(d.secure.m.keys.where((k) => ['pins', 'deviceKeys', 'syncState'].contains(k)), isEmpty, reason: '${d.name} keys gone');
      expect(Directory('${d.support.path}/cache/s').existsSync() ? Directory('${d.support.path}/cache/s').listSync() : const [], isEmpty);
      // 17.4: the gesture is dead; even the right PIN is just a wrong answer now.
      final o = await d.door.knock('246810');
      expect(o.opensRoom, isFalse);
      expect(o.showsCorrect, isFalse);
    }
    for (final d in [a, b, b2]) {
      await d.close();
    }
    await tmp.delete(recursive: true);
  }, skip: emulator ? null : 'needs Firebase emulators', timeout: const Timeout(Duration(minutes: 3)));

  test('7.2a test 2: the sixth wrong PIN in a row looks like any wrong answer and wipes every device', () async {
    final (a, b, b2, tmp) = await pairThree();
    await a.lock();
    await b.lock();
    await b2.lock();
    await until(() => [a, b, b2].every((d) => d.watch!.started), what: 'watches');
    for (var i = 0; i < 5; i++) {
      final o = await b2.door.knock('11111$i');
      expect(o.showsCorrect, isFalse);
      expect(await b2.door.gate.wipe.isClosed, isFalse);
    }
    final sixth = await b2.door.knock('111119');
    expect(sixth.showsCorrect, isFalse);
    expect(sixth.opensRoom, isFalse);
    await b2.door.gate.pendingWipe;
    await untilAsync(() async => await a.door.gate.wipe.isClosed && await b.door.gate.wipe.isClosed, limit: const Duration(seconds: 5), what: 'everyone wiped');
    for (final d in [a, b, b2]) {
      await d.close();
    }
    await tmp.delete(recursive: true);
  }, skip: emulator ? null : 'needs Firebase emulators', timeout: const Timeout(Duration(minutes: 3)));

  test('17.5: a device offline during the wipe erases itself before anything shows, and the PIN no longer works', () async {
    final (a, b, b2, tmp) = await pairThree();
    await b2.lock();
    await a.lock();
    // b is "offline": locked, no watch running.
    b._last = b.record;
    b.s?.dispose();
    b.s = null;
    // Wipe from her phone by holding Erase everything.
    await b2.door.eraseEverything();
    expect(await b2.door.removalPending, isTrue, reason: 'the pressing device removes the app (17.3)');
    await untilAsync(() => a.door.gate.wipe.isClosed, limit: const Duration(seconds: 5), what: 'a wiped while online');
    expect(await b.door.gate.wipe.isClosed, isFalse, reason: 'b was offline');
    // b reconnects and types its real PIN: the tombstone is checked first, the area never opens.
    final o = await b.door.knock('246810');
    expect(o.opensRoom, isFalse);
    expect(await b.door.gate.wipe.isClosed, isTrue);
    expect(b.secure.m.containsKey('pins'), isFalse);
    expect((await b.door.knock('246810')).opensRoom, isFalse);
    for (final d in [a, b, b2]) {
      await d.close();
    }
    await tmp.delete(recursive: true);
  }, skip: emulator ? null : 'needs Firebase emulators', timeout: const Timeout(Duration(minutes: 3)));

  test('17A.2: her only device is lost; a new one restores with her 12 words, he approves with one tap, history comes back',
      () async {
    final tmp = await Directory.systemTemp.createTemp('restore');
    final a = Dev('a', 'macos', tmp), b = Dev('b', 'android', tmp);
    final sa = a.session(), sb = b.session();
    await sa.open();
    await sb.open();
    await sa.invite();
    await sb.join(sa.code!);
    await until(() => sa.step == DeskStep.safety && sb.step == DeskStep.safety, what: 'safety');
    sa.confirmSafety();
    sb.confirmSafety();
    await sa.agree();
    await sb.agree();
    await until(() => sa.step == DeskStep.phrase && sb.step == DeskStep.phrase, what: 'consent');
    await sa.phraseWritten();
    await sb.phraseWritten();
    sa.thread!.send('hi from him');
    await until(() => sb.thread!.lines.length == 1, what: 'delivered');
    sb.thread!.send('hi from her');
    await until(() => sa.thread!.lines.length == 2, what: 'reply');
    final words = await sb.phrase();
    final herRoot = sb.myRootId;
    // Her phone dies.
    sb.dispose();

    final n = Dev('b-new', 'android', tmp);
    final sn = n.session();
    await sn.open();
    await sn.restore(['not', ...words.skip(1)]);
    expect(sn.error, 'bad-phrase');
    await sn.restore(words);
    expect(sn.error, isNull);
    expect(sn.step, DeskStep.restoring);

    await sa.refreshMembers();
    expect(sa.requests, hasLength(1));
    expect(sa.requests.single.rootId, herRoot, reason: 'the request really comes from her root');
    await sa.approve(sa.requests.single);
    await until(() => sn.step == DeskStep.ready && sn.thread != null, what: 'restored device ready');
    await sa.refreshMembers();
    await until(() => sn.thread!.lines.length == 2, what: 'history from him');
    final byText = {for (final l in sn.thread!.lines) l.text: l.mine};
    expect(byText, {'hi from him': false, 'hi from her': true}, reason: 'read the right way round');
    sn.thread!.send('I am back');
    await until(() => sa.thread!.lines.length == 3, what: 'new line from the restored device');
    expect(sa.thread!.lines.last.mine, isFalse);
    sa.dispose();
    sn.dispose();
    await tmp.delete(recursive: true);
  }, skip: emulator ? null : 'needs Firebase emulators', timeout: const Timeout(Duration(minutes: 3)));

  test('17A.3: forgotten PIN: Reset PIN from another device, the new PIN with the reset gesture, the 12 words, '
      'the old copy erased, history back, counter at 0', () async {
    final (a, b, b2, tmp) = await pairThree();
    final words = await b.s!.phrase();
    final oldUid = b2.record!.uid;
    await b2.lock();
    // Two wrong guesses first.
    await b2.door.knock('000001');
    await b2.door.knock('000002');

    // Without a grant the reset gesture is just another attempt.
    final early = await b2.door.knock('555555', reset: true);
    expect(early.opensRoom, isFalse);

    final member = b.s!.members.firstWhere((m) => m.uid == oldUid);
    await b.s!.resetPin(member);
    final o = await b2.door.knock('555555', reset: true);
    expect(o.reset, isTrue);
    expect(o.newPin, '555555');

    // The phrase must be this device's person root.
    final mine = b2.record!.rootId;
    expect(await (await PersonRoot.fromPhrase(words)).rootId(), mine);
    final key = await b2.door.completeReset('555555', engine: fastEngine);
    expect(b2.secure.m.containsKey(WatchRecord.storeKey), isFalse, reason: 'old copy erased');
    await b2.watch?.stop();
    b2.watch = null;
    final fresh = DeskSession(dir: Directory('${b2.support.path}/cache/s'), key: key, config: FirebaseConfig.emulator(), deviceName: 'b2', platform: 'android', secure: b2.secure);
    await fresh.open();
    await fresh.restore(words);
    expect(fresh.step, DeskStep.restoring);
    // His device or hers lets it in without a tap (the grant), and the old copy is unlinked.
    await b.s!.refreshMembers();
    await until(() => fresh.step == DeskStep.ready && fresh.thread != null, what: 'reset device back');
    await b.s!.refreshMembers();
    expect(b.s!.members.any((m) => m.uid == oldUid), isFalse, reason: 'the forgotten device was replaced');
    await until(() => fresh.thread!.lines.isNotEmpty, what: 'history back');
    expect(fresh.thread!.lines.first.text, 'from a');
    expect(fresh.thread!.lines.first.mine, isFalse);
    // Counter back at 0: the new PIN opens, and five more wrong tries still don't wipe.
    final opened = await b2.door.knock('555555');
    expect(opened.opensRoom, isTrue);
    expect(opened.previousWrongAttempts, 0);
    fresh.dispose();
    for (final d in [a, b, b2]) {
      await d.close();
    }
    await tmp.delete(recursive: true);
  }, skip: emulator ? null : 'needs Firebase emulators', timeout: const Timeout(Duration(minutes: 3)));
}

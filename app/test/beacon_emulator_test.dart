// Needs the Firebase emulators (auth + database). Silent SOS: sent from Practice with the private area locked, seen
// only by the other person, live place updates, and stopped by the same gesture.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/margin/desk_session.dart';
import 'package:rankwise/sync/auth.dart';
import 'package:rankwise/sync/beacon.dart';
import 'package:rankwise/sync/firebase_config.dart';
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
  test('silent SOS reaches only the other person, live, and the same gesture stops it', () async {
    final tmp = await Directory.systemTemp.createTemp('beacon');
    final key = Uint8List.fromList(List.generate(32, (i) => i * 7));
    final stores = <String, MemSecure>{};
    DeskSession make(String name, String platform) => DeskSession(
        dir: Directory('${tmp.path}/$name'), key: key, config: FirebaseConfig.emulator(), deviceName: name, platform: platform,
        secure: stores.putIfAbsent(name, MemSecure.new), cueChoices: const ["Kirchhoff's laws"]);
    final a = make('a', 'macos'), b = make('b', 'android');
    await a.open();
    await b.open();
    await a.invite();
    await b.join(a.code!);
    await until(() => a.step == DeskStep.ready && b.step == DeskStep.ready && a.thread != null && b.thread != null, what: 'paired');
    // b links a Mac of its own: it must never see b's signals.
    final code = await b.linkCode();
    final b2 = make('b2', 'macos');
    await b2.open();
    await b2.linkThis(code!);
    await until(() => b2.step == DeskStep.ready && b2.thread != null, what: 'b2 linked');
    await a.refreshMembers();
    await b.refreshMembers();

    // Keys: b's kit lists a's device only; a learns b's key while both are open.
    final kit = BeaconKit.decode(await stores['b']!.read(BeaconKit.storeKey))!;
    expect(kit.theirUids, [a.state!.uid]);
    await until(() => a.beacons!.keys.containsKey(b.state!.deviceId), what: 'a has b key');

    // b locks; a's Mac is locked too, with only its watch running.
    final recB = WatchRecord.decode(await stores['b']!.read(WatchRecord.storeKey))!;
    b.dispose();
    final recA = WatchRecord.decode(await stores['a']!.read(WatchRecord.storeKey))!;
    final authA = FirebaseAuthClient(FirebaseConfig.emulator())..restore(uid: recA.uid, refreshToken: recA.refreshToken);
    final dbA = Rtdb(FirebaseConfig.emulator(), authA);
    var signalsSeen = 0;
    final w = MailboxWatch(db: dbA, record: recA, onArrival: (_) {}, onReadElsewhere: () {},
        onSignals: (box) => signalsSeen += (box as Map).values.where(Beacon.isBeacon).length)
      ..start();

    // From b's Practice screen: the gesture.
    final authB = FirebaseAuthClient(FirebaseConfig.emulator())..restore(uid: recB.uid, refreshToken: recB.refreshToken);
    final dbB = Rtdb(FirebaseConfig.emulator(), authB);
    var lat = 12.9716;
    final sender = BeaconSender(db: dbB, kit: kit, place: () async => (lat: lat, lon: 77.5946, accuracy: 15.0), every: const Duration(seconds: 1));
    expect(await sender.toggle(), isTrue);
    await until(() => a.beacons!.showing != null, what: 'a sees the signal');
    expect(a.beacons!.showing!.lat, closeTo(12.9716, 1e-9));
    await until(() => signalsSeen > 0, what: 'the locked watch notices (and pings like a new line)');

    // Live: the place moves.
    lat = 12.9800;
    await until(() => (a.beacons!.showing?.lat ?? 0) > 12.979, what: 'live update');

    // Seen hides it until a newer signal.
    a.beacons!.dismiss();
    expect(a.beacons!.showing, isNull);
    await until(() => a.beacons!.showing != null, what: 'next update shows again');

    // Stop: the same gesture.
    expect(await sender.toggle(), isFalse);
    await until(() => a.beacons!.showing == null && a.beacons!.current?.on == false, what: 'stopped');

    // Never to b's own other device, and nothing went into the conversation.
    expect(b2.beacons!.current, isNull);
    expect(a.thread!.lines, isEmpty);

    sender.dispose();
    await w.stop();
    dbA.close();
    dbB.close();
    authA.close();
    authB.close();
    a.dispose();
    b2.dispose();
    await tmp.delete(recursive: true);
  }, skip: emulator ? null : 'needs Firebase emulators', timeout: const Timeout(Duration(minutes: 3)));
}

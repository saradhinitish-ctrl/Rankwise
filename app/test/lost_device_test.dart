import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/crypto/identity.dart';
import 'package:rankwise/sync/beacon.dart';
import 'package:rankwise/sync/lost_device.dart';
import 'package:rankwise/vault/door.dart';
import 'package:rankwise/vault/pin_set.dart';
import 'package:rankwise/vault/stores.dart';

class MemSecure implements SecureStore {
  final m = <String, Uint8List>{};
  @override
  Future<void> delete(String key) async => m.remove(key);
  @override
  Future<Uint8List?> read(String key) async => m[key];
  @override
  Future<void> write(String key, List<int> value) async => m[key] = Uint8List.fromList(value);
}

final fastEngine = PinEngine(memoryKiB: 1024, iterations: 1);

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('lost'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('a held device: the right PIN reads as wrong without counting, the quick key is refused; release opens again', () async {
    final secure = MemSecure();
    final door = await Door.open(supportDir: dir, secure: secure, engine: fastEngine)..keepQuickKey = true;
    await door.setPins(room: '246810', engine: fastEngine);
    expect((await door.knock('246810')).opensRoom, isTrue);
    expect(await door.quickOpen(), isNotNull);

    await door.settings.write(HoldState.key, HoldState(true, 5).encode());
    final o = await door.knock('246810');
    expect(o.opensRoom, isFalse);
    expect(o.showsCorrect, isFalse);
    expect(await door.quickOpen(), isNull);
    // Not counted towards the wrong-PIN limit: many tries never wipe.
    for (var i = 0; i < 12; i++) {
      await door.knock('246810');
    }
    expect(await door.gate.wipe.isClosed, isFalse);

    await door.settings.write(HoldState.key, HoldState(false, 6).encode());
    expect((await door.knock('246810')).opensRoom, isTrue);
    expect(await door.quickOpen(), isNotNull);
  });

  test('hold commands: round trip; other records are not holds', () async {
    final mine = await DeviceKeys.fromSeed('dev-a', Uint8List.fromList(List.generate(64, (i) => i)));
    final c = await HoldCommand.sign(mine, pid: 'p1', target: 'u2', on: true, at: 42, issuerUid: 'u1');
    final back = HoldCommand.decode(c.encode())!;
    expect([back.pid, back.target, back.on, back.at, back.issuerUid], ['p1', 'u2', true, 42, 'u1']);
    expect(HoldCommand.decode('b1.xyz'), isNull, reason: 'a signal record is not a hold');
    expect(HoldCommand.decode(42), isNull);
  });

  test('signal records: sealed with the sender key, unreadable without it', () async {
    final kit = BeaconKit(pid: 'p1', uid: 'u1', deviceId: 'd1', key: Uint8List.fromList(List.filled(32, 7)), theirUids: const ['u2']);
    final rec = await Beacon(on: true, at: DateTime.fromMillisecondsSinceEpoch(1000), lat: 1.5, lon: 2.5, accuracy: 9).seal(kit);
    expect(rec.contains('1.5'), isFalse);
    final b = await Beacon.open(rec, 'p1', {'d1': kit.key});
    expect([b!.on, b.lat, b.lon, b.from], [true, 1.5, 2.5, 'd1']);
    expect(await Beacon.open(rec, 'p2', {'d1': kit.key}), isNull, reason: 'another pair');
    expect(await Beacon.open(rec, 'p1', {'d1': Uint8List(32)}), isNull, reason: 'another key');
    expect(await Beacon.open(rec, 'p1', const {}), isNull);
    expect(BeaconKit.decode(kit.encode())!.theirUids, ['u2']);
  });
}

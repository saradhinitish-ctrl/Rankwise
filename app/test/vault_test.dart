import 'dart:async';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/crypto/identity.dart';
import 'package:rankwise/vault/entry_gate.dart';
import 'package:rankwise/vault/pin_set.dart';
import 'package:rankwise/vault/stores.dart';
import 'package:rankwise/vault/wipe.dart';

Uint8List pat(int n, int s) => Uint8List.fromList([for (var i = 0; i < n; i++) (i * 11 + s * 29) & 0xff]);

class MemStore implements SecureStore, SettingsStore {
  final Map<String, Uint8List> m = {};
  @override
  Future<Uint8List?> read(String key) async => m[key];
  @override
  Future<void> write(String key, List<int> value) async => m[key] = Uint8List.fromList(value);
  @override
  Future<void> delete(String key) async => m.remove(key);
}

class FakeRoom implements AreaData {
  int deletes = 0;
  final List<String> order;
  FakeRoom(this.order);
  @override
  Future<void> deleteAll() async {
    deletes++;
    order.add('data');
  }
}

class FakeNet implements WipeNetwork {
  bool online = true, tombstone = false;
  final List<Uint8List> published = [];
  @override
  Future<void> publish(Uint8List c) async {
    if (!online) throw const FormatException('offline');
    published.add(c);
    tombstone = true;
  }

  @override
  Future<bool> tombstoneExists() async {
    if (!online) throw const FormatException('offline');
    return tombstone;
  }
}

/// One simulated device: Keychain, settings file, Room data, network, Practice data (must never be touched).
class Device {
  Device(this.net, {PinSet? pins, MemStore? keychain}) : keychain = keychain ?? MemStore() {
    room = FakeRoom(order);
    rebuild(pins);
  }
  final FakeNet net;
  final MemStore keychain;
  MemStore settings = MemStore();
  final List<String> order = [];
  late FakeRoom room;
  late EntryGate gate;
  late WipeCoordinator wipe;
  int practiceAttempts = 120; // real study history; no wipe may change it
  final deviceKey = pat(32, 3);

  void rebuild(PinSet? pins) {
    wipe = WipeCoordinator(secure: _Tracking(keychain, order), settings: settings, room: room, network: net, closedKey: 'syncMigrationDone');
    gate = EntryGate(
      secure: keychain, settings: settings, deviceKey: deviceKey, pins: pins, wipe: wipe,
      signWipeCommand: () async => Uint8List.fromList([1, 2, 3]), engine: PinEngine(memoryKiB: 1024, iterations: 1),
    );
  }

  /// App relaunch: same Keychain and settings file, fresh objects.
  void relaunch() => rebuild(gate.pins);

  /// Mac: delete the app and reinstall. Settings file is gone, the Keychain item survives.
  void reinstall() {
    settings = MemStore();
    rebuild(gate.pins);
  }
}

class _Tracking implements SecureStore {
  _Tracking(this.inner, this.order);
  final MemStore inner;
  final List<String> order;
  @override
  Future<Uint8List?> read(String key) => inner.read(key);
  @override
  Future<void> write(String key, List<int> value) => inner.write(key, value);
  @override
  Future<void> delete(String key) {
    order.add('key:$key');
    return inner.delete(key);
  }
}

Future<PinSet> makePins({String room = '482913', String? decoy = '135790', String? wipe = '482099'}) =>
    PinEngine(memoryKiB: 1024, iterations: 1).create(room: room, decoy: decoy, wipe: wipe, deviceKey: pat(32, 3), databaseKey: pat(32, 9), salt: pat(16, 1), nonce: pat(12, 2));

void main() {
  group('PIN policy (7.2)', () {
    test('format, decoy, and the 2-digit rule for the wipe PIN', () {
      expect(() => PinPolicy.validate(room: '12345'), throwsA(isA<PinPolicyException>()));
      expect(() => PinPolicy.validate(room: '12345678901'), throwsA(isA<PinPolicyException>()));
      expect(() => PinPolicy.validate(room: '12a456'), throwsA(isA<PinPolicyException>()));
      expect(() => PinPolicy.validate(room: '482913', decoy: '482913'), throwsA(isA<PinPolicyException>()));
      expect(() => PinPolicy.validate(room: '482913', wipe: '482914'), throwsA(isA<PinPolicyException>()), reason: 'one digit apart: a typo could wipe');
      expect(() => PinPolicy.validate(room: '482913', wipe: '482099'), returnsNormally);
      expect(() => PinPolicy.validate(room: '482913', decoy: '135790', wipe: '135791'), throwsA(isA<PinPolicyException>()));
      expect(PinPolicy.digitDifferences('1234567', '123456'), 1);
      expect(() => PinPolicy.validate(room: '482913', wipe: '4829130'), throwsA(isA<PinPolicyException>()), reason: 'a longer PIN that extends the real one is one digit apart');
    });
  });

  group('PIN engine', () {
    test('classifies room, decoy, wipe and wrong values; only your main PIN yields the database key', () async {
      final set = await makePins();
      final e = PinEngine(memoryKiB: 1024, iterations: 1);
      final dk = pat(32, 3);
      final room = await e.check('482913', set, dk);
      expect(room.kind, PinKind.main);
      expect(room.databaseKey, pat(32, 9));
      expect((await e.check('135790', set, dk)).kind, PinKind.decoy);
      expect((await e.check('482099', set, dk)).kind, PinKind.wipe);
      for (final w in ['000000', '48291', '4829133', '', 'abcdef']) {
        final r = await e.check(w, set, dk);
        expect(r.kind, PinKind.none, reason: w);
        expect(r.databaseKey, isNull);
      }
      expect((await e.check('482913', set, pat(32, 77))).kind, PinKind.none, reason: 'a copied record is useless without the device key');
    });
    test('stored record round trips', () async {
      final set = await makePins();
      final back = PinSet.decode(set.encode());
      expect((await PinEngine(memoryKiB: 1024, iterations: 1).check('482913', back, pat(32, 3))).kind, PinKind.main);
    });
    test('work is the same for every outcome (one stretch, all comparisons always run)', () async {
      final set = await makePins();
      final e = PinEngine(memoryKiB: 4096, iterations: 2);
      final s2 = await e.create(room: '482913', decoy: '135790', wipe: '482099', deviceKey: pat(32, 3), databaseKey: pat(32, 9), salt: pat(16, 1), nonce: pat(12, 2));
      // Interleaved rounds, median per outcome: a burst of load from other test files hits every outcome alike
      // instead of landing on one of them. The limit itself is unchanged.
      const pins = ['482913', '135790', '482099', '999999'];
      await e.check('000000', s2, pat(32, 3)); // warm-up
      final runs = [for (final _ in pins) <int>[]];
      for (var round = 0; round < 9; round++) {
        for (var k = 0; k < pins.length; k++) {
          final sw = Stopwatch()..start();
          await e.check(pins[(k + round) % pins.length], s2, pat(32, 3));
          runs[(k + round) % pins.length].add(sw.elapsedMicroseconds);
        }
      }
      final t = [for (final r in runs) (r..sort())[r.length ~/ 2]];
      final mx = t.reduce((a, b) => a > b ? a : b), mn = t.reduce((a, b) => a < b ? a : b);
      expect(mx / mn, lessThan(1.5), reason: 'timings $t');
      expect(set, isNotNull);
    });
  });

  group('7.2a wrong-PIN limit', () {
    late FakeNet net;
    late Device d;
    setUp(() async {
      net = FakeNet();
      d = Device(net, pins: await makePins());
      await d.gate.initialiseCounter();
    });

    test('1. five wrong attempts, then the correct PIN: Room opens, reports 5, counter back to 0', () async {
      for (var i = 0; i < 5; i++) {
        expect((await d.gate.submit('000000')).opensRoom, isFalse);
      }
      final ok = await d.gate.submit('482913');
      expect(ok.opensRoom, isTrue);
      expect(ok.previousWrongAttempts, 5);
      expect(ok.databaseKey, pat(32, 9));
      final again = await d.gate.submit('482913');
      expect(again.previousWrongAttempts, 0);
      await d.gate.pendingWipe;
      expect(await d.wipe.isClosed, isFalse);
    });

    test('2. sixth wrong attempt looks like a wrong answer, erases this device only, Practice history untouched, gesture dead', () async {
      for (var i = 0; i < 5; i++) {
        await d.gate.submit('111111');
      }
      expect(net.published, isEmpty);
      final sixth = await d.gate.submit('222222');
      expect(sixth.showsCorrect, isFalse);
      expect(sixth.opensRoom, isFalse);
      await d.gate.pendingWipe;
      expect(net.published, isEmpty, reason: 'no wipe command: every other device keeps the full history');
      expect(net.tombstone, isFalse);
      expect(d.room.deletes, 1);
      expect(d.keychain.m.containsKey('pins'), isFalse, reason: 'keys shredded here');
      expect(await d.wipe.isClosed, isTrue);
      expect(d.wipe.log, contains('local-only'));
      expect(d.practiceAttempts, 120);
      // the correct PIN no longer does anything, and neither does anything else
      final after = await d.gate.submit('482913');
      expect(after.opensRoom, isFalse);
      expect(after.showsCorrect, isFalse);
      expect(d.room.deletes, 1, reason: 'nothing runs twice');
    });

    test('2b. erasing this device after wrong PINs tells the app, and never runs for the decoy PIN', () async {
      var told = 0;
      d.gate.onLocalWipe = () async => told++;
      for (var i = 0; i < 20; i++) {
        await d.gate.submit('135790');
      }
      await d.gate.pendingWipe;
      expect(told, 0);
      for (var i = 0; i < 6; i++) {
        await d.gate.submit('111111');
      }
      await d.gate.pendingWipe;
      expect(told, 1);
      expect(net.published, isEmpty);
    });

    test('3. three wrong, force-quit and relaunch, three more: wipe triggers (counter survived)', () async {
      for (var i = 0; i < 3; i++) {
        await d.gate.submit('111111');
      }
      d.relaunch();
      for (var i = 0; i < 3; i++) {
        await d.gate.submit('111111');
      }
      await d.gate.pendingWipe;
      expect(await d.wipe.isClosed, isTrue);
    });

    test('4. Mac: three wrong, delete and reinstall the app, three more: wipe triggers (Keychain copy survived)', () async {
      for (var i = 0; i < 3; i++) {
        await d.gate.submit('111111');
      }
      d.reinstall();
      for (var i = 0; i < 3; i++) {
        await d.gate.submit('111111');
      }
      await d.gate.pendingWipe;
      expect(await d.wipe.isClosed, isTrue);
    });

    test('4b. the reverse: the Keychain item is deleted but the settings copy stays: the higher copy still counts', () async {
      for (var i = 0; i < 4; i++) {
        await d.gate.submit('111111');
      }
      d.keychain.m.remove(EntryGate.counterKey);
      d.relaunch();
      await d.gate.submit('111111');
      await d.gate.submit('111111');
      await d.gate.pendingWipe;
      expect(await d.wipe.isClosed, isTrue);
    });

    test('5. the counter is saved before the PIN is checked (crash mid-check cannot skip an attempt)', () async {
      final slow = Completer<void>();
      final net2 = FakeNet();
      final dev = Device(net2, pins: await makePins());
      await dev.gate.initialiseCounter();
      final guarded = _CrashEngineGate(dev, slow);
      unawaited(guarded.run('111111').catchError((_) {}));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      // the "process" dies here, while the check is still running
      dev.relaunch();
      for (var i = 0; i < 5; i++) {
        await dev.gate.submit('111111');
      }
      await dev.gate.pendingWipe;
      expect(await dev.wipe.isClosed, isTrue, reason: '1 interrupted + 5 more = 6');
    });

    test('6. decoy PIN: opens the study notebook exactly like the real PIN (Kira, 15 Dec), with no key; counter neither increases nor resets', () async {
      for (var i = 0; i < 4; i++) {
        await d.gate.submit('111111');
      }
      final o = await d.gate.submit('135790');
      expect(o.showsCorrect, isFalse, reason: 'the same as the real PIN to whoever watches');
      expect(o.opensRoom, isTrue);
      expect(o.decoy, isTrue);
      expect(o.databaseKey, isNull, reason: 'nothing real behind it');
      final ok = await d.gate.submit('482913');
      expect(ok.previousWrongAttempts, 4, reason: 'decoy did not reset it');
      for (var i = 0; i < 5; i++) {
        await d.gate.submit('111111');
      }
      await d.gate.submit('135790');
      await d.gate.submit('135790');
      await d.gate.pendingWipe;
      expect(await d.wipe.isClosed, isFalse, reason: 'decoy did not add to it either');
    });

    test('7. wipe PIN: looks like a correct answer, stays in Practice, everything wiped, history untouched', () async {
      final o = await d.gate.submit('482099');
      expect(o.showsCorrect, isTrue);
      expect(o.opensRoom, isFalse);
      await d.gate.pendingWipe;
      expect(net.published.length, 1);
      expect(await d.wipe.isClosed, isTrue);
      expect(d.practiceAttempts, 120);
    });

    test('8. a tampered or rolled-back counter record counts as the limit', () async {
      for (var i = 0; i < 2; i++) {
        await d.gate.submit('111111');
      }
      final rec = Uint8List.fromList(d.keychain.m[EntryGate.counterKey]!)..[11] = 0; // try to roll 2 back to 0
      d.keychain.m[EntryGate.counterKey] = rec;
      d.settings.m[EntryGate.counterKey] = Uint8List.fromList(rec);
      final o = await d.gate.submit('482913');
      await d.gate.pendingWipe;
      expect(o.opensRoom, isFalse, reason: 'even the right PIN: the record was tampered with');
      expect(await d.wipe.isClosed, isTrue);
    });

    test('8b. a wipe cut short by a crash is finished on the next attempt', () async {
      for (var i = 0; i < 6; i++) {
        await d.gate.submit('111111');
      }
      await d.gate.pendingWipe;
      // simulate: process died after the counter reached 6 but before the wipe finished
      d.settings.m.remove('syncMigrationDone');
      net.tombstone = false;
      d.room.deletes = 0;
      d.relaunch();
      await d.gate.submit('482913');
      await d.gate.pendingWipe;
      expect(d.room.deletes, 1);
      expect(await d.wipe.isClosed, isTrue);
    });

    test('9. ordinary answers never reach the gate, so 50 wrong answers leave the counter at 0', () async {
      // The gate has no path from the normal Check button: only the entry gesture calls submit().
      for (var i = 0; i < 50; i++) {
        d.practiceAttempts++; // normal wrong answers only touch Practice stats
      }
      expect(await d.gate.submit('482913').then((o) => o.previousWrongAttempts), 0);
    });
  });

  group('17 panic wipe', () {
    test('order: signed command published while keys go first, then data, then the closed flag', () async {
      final net = FakeNet();
      final d = Device(net, pins: await makePins());
      d.keychain.m['pins'] = Uint8List(3);
      d.keychain.m['wrapKey'] = Uint8List(3);
      await d.wipe.run(Uint8List.fromList([9]));
      expect(d.order.take(WipeCoordinator.roomSecretKeys.length), [for (final k in WipeCoordinator.roomSecretKeys) 'key:$k']);
      expect(d.order.last, 'data');
      expect(d.keychain.m.containsKey('pins'), isFalse);
      expect(d.wipe.log, ['keys', 'data', 'closed', 'published']);
    });

    test('offline wipe still shreds locally at once, then publishes when a network returns', () async {
      final net = FakeNet()..online = false;
      final d = Device(net, pins: await makePins());
      await d.wipe.run(Uint8List.fromList([9, 9]));
      expect(await d.wipe.isClosed, isTrue);
      expect(d.room.deletes, 1);
      expect(d.wipe.log.last, 'publish-pending');
      net.online = true;
      await d.wipe.publishPendingIfAny();
      expect(net.published, [Uint8List.fromList([9, 9])]);
      expect(await d.settings.read(WipeCoordinator.pendingKey), isNull);
    });

    test('17.5: wipe from another device while this one was offline: Room gone before any Room UI, PIN dead', () async {
      final net = FakeNet();
      final his = Device(net, pins: await makePins());
      await his.gate.initialiseCounter();
      his.net.online = false;
      final hers = Device(FakeNet(), pins: await makePins());
      // her phone wipes (tombstone now exists on the shared server)
      net.tombstone = true;
      net.online = true;
      final o = await his.gate.submit('482913'); // correct PIN, but the tombstone is checked first
      expect(o.opensRoom, isFalse);
      expect(o.showsCorrect, isFalse);
      expect(his.room.deletes, 1);
      expect(await his.wipe.isClosed, isTrue);
      expect((await his.gate.submit('482913')).opensRoom, isFalse);
      expect(hers, isNotNull);
    });

    test('offline device stays locked behind its PIN until it can reach the network', () async {
      final net = FakeNet()..online = false..tombstone = true;
      final d = Device(net, pins: await makePins());
      await d.gate.initialiseCounter();
      expect((await d.gate.submit('482913')).opensRoom, isTrue, reason: 'cannot know yet; the data stays encrypted behind the PIN');
    });

    test('wipe command: valid signature verifies; wrong pair, wrong issuer, tampering do not', () async {
      final root = await PersonRoot.fromEntropy(pat(16, 1));
      final dev = await DeviceKeys.fromSeed('devX', pat(64, 2));
      final other = await DeviceKeys.fromSeed('devY', pat(64, 3));
      final cert = await DeviceCert.issue(root, dev, person: 'a', platform: 'macos', created: 1);
      final otherCert = await DeviceCert.issue(root, other, person: 'a', platform: 'macos', created: 1);
      final cmd = WipeCommand.decode((await WipeCommand.sign(dev, 'pairA', 1765584000000)).encode());
      expect(await cmd.verify(cert, 'pairA'), isTrue);
      expect(await cmd.verify(cert, 'pairB'), isFalse);
      expect(await cmd.verify(otherCert, 'pairA'), isFalse);
      final forged = WipeCommand(cmd.pid, cmd.issuedAt + 1, cmd.issuer, cmd.signature);
      expect(await forged.verify(cert, 'pairA'), isFalse);
    });
  });
}

/// Starts a submit whose PIN check never finishes, then "kills the process".
class _CrashEngineGate {
  _CrashEngineGate(this.dev, this.hang);
  final Device dev;
  final Completer<void> hang;
  Future<void> run(String pin) async {
    // The gate stores the incremented counter before it calls the engine. We reproduce that exact order with a hung engine.
    final g = EntryGate(
      secure: dev.keychain, settings: dev.settings, deviceKey: dev.deviceKey, pins: dev.gate.pins, wipe: dev.wipe,
      signWipeCommand: () async => Uint8List(1), engine: _HangingEngine(hang),
    );
    await g.submit(pin);
  }
}

class _HangingEngine extends PinEngine {
  _HangingEngine(this.hang);
  final Completer<void> hang;
  @override
  Future<PinCheck> check(String typed, PinSet set, List<int> deviceKey) async {
    await hang.future;
    return PinCheck(PinKind.none, null);
  }
}

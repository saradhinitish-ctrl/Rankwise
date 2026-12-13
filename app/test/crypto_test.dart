import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/crypto/bip39.dart';
import 'package:rankwise/crypto/bundle.dart';
import 'package:rankwise/crypto/identity.dart';
import 'package:rankwise/crypto/media.dart';
import 'package:rankwise/crypto/pin_vault.dart';
import 'package:rankwise/crypto/primitives.dart';
import 'package:rankwise/crypto/safety.dart';
import 'package:rankwise/crypto/session.dart';

Map<String, dynamic> vec(String n) => jsonDecode(File('../shared/vectors/$n.json').readAsStringSync()) as Map<String, dynamic>;
Uint8List pattern(int n, int salt) => Uint8List.fromList([for (var i = 0; i < n; i++) (i * 7 + salt * 31 + (i >> 8)) & 0xff]);

void main() {
  group('shared vectors', () {
    test('phrase -> root', () async {
      final v = vec('phrase_root');
      for (final who in ['a', 'b']) {
        final ent = unhex(v[who]['entropy'] as String);
        expect(await Bip39.fromEntropy(ent), v[who]['words']);
        final root = await PersonRoot.fromPhrase((v[who]['words'] as List).cast<String>());
        expect(hex(root.publicKey), v[who]['rootPublic']);
        expect(await root.rootId(), v[who]['rootId']);
      }
    });
    test('device certificate', () async {
      final v = vec('device_cert');
      final root = await PersonRoot.fromEntropy(unhex(vec('phrase_root')['a']['entropy'] as String));
      final d = await DeviceKeys.fromSeed(v['deviceId'] as String, unhex(v['deviceSeed'] as String));
      final cert = await DeviceCert.issue(root, d, person: v['person'] as String, platform: v['platform'] as String, created: v['created'] as int);
      expect(hex(cert.encode()), v['certificate']);
      final parsed = await DeviceCert.decodeAndVerify(unhex(v['certificate'] as String));
      expect(parsed.deviceId, 'dev-a1');
      expect(await parsed.rootId(), await root.rootId());
    });
    test('pair root, day re-key, chain', () async {
      final p = vec('pair_root');
      final a = await DeviceKeys.fromSeed('dev-a1', unhex(vec('device_cert')['deviceSeed'] as String));
      final b = await DeviceKeys.fromSeed('dev-b1', pattern(64, 4));
      final shared = await Prim.xShared(a.agreement, b.agreePublic);
      expect(hex(shared), p['staticShared']);
      // the other side computes the same secret
      expect(hex(await Prim.xShared(b.agreement, a.agreePublic)), p['staticShared']);
      final root0 = await pairRoot(staticShared: shared, pid: p['pid'] as String, sender: 'dev-a1', recipient: 'dev-b1');
      expect(hex(root0), p['root']);
      final r = vec('day_rekey');
      final dA = await Prim.xFromSeed(unhex(r['daySeedA'] as String)), dB = await Prim.xFromSeed(unhex(r['daySeedB'] as String));
      final ds = await Prim.xShared(dA, await Prim.xPublic(dB));
      final root1 = await rekey(oldRoot: root0, dayShared: ds, day: r['day'] as int);
      expect(hex(root1), r['newRoot']);
      final c = await SendChain.start(root1);
      expect([for (var i = 0; i < 5; i++) hex((await c.next()).key)], vec('chain')['messageKeys']);
    });
    test('bundle opens', () async {
      final v = vec('bundle');
      final out = await Bundle.open(messageKey: unhex(v['messageKey'] as String), envelope: unhex(v['envelope'] as String), pid: v['pid'] as String, sender: v['sender'] as String, recipient: v['recipient'] as String);
      expect(hex(out), v['records']);
    });
    test('media chunks', () async {
      final v = vec('media');
      final chunks = [for (final c in (v['chunks'] as List)) unhex(c as String)];
      final plain = await MediaCipher.decrypt(unhex(v['key'] as String), v['blobId'] as String, chunks);
      expect(hex(await Prim.sha256(plain)), v['plaintextSha256']);
      expect(plain.length, v['plaintextLength']);
      final again = await MediaCipher.encrypt(unhex(v['key'] as String), v['blobId'] as String, plain);
      expect([for (final c in again) hex(c)], v['chunks']);
    });
    test('safety code is symmetric and matches', () async {
      final v = vec('safety');
      final ab = await safetyCode(unhex(v['rootA'] as String), unhex(v['rootB'] as String));
      final ba = await safetyCode(unhex(v['rootB'] as String), unhex(v['rootA'] as String));
      expect(ab.emojis, v['emojis']);
      expect(ab.digits, v['digits']);
      expect(ba.digits, ab.digits);
      expect(ab.digits.length, 12);
    });
    test('pin vault', () async {
      final v = vec('pin_vault');
      final vault = PinVault(memoryKiB: v['memoryKiB'] as int, iterations: v['iterations'] as int);
      final db = await vault.unwrap(pin: v['pin'] as String, deviceKey: unhex(v['deviceKey'] as String), blob: unhex(v['blob'] as String));
      expect(hex(db), v['databaseKey']);
    });
  });

  group('recovery phrase', () {
    test('standard BIP-39 reference: zero entropy', () async {
      final w = await Bip39.fromEntropy(Uint8List(16));
      expect(w.take(11).every((x) => x == 'abandon'), isTrue);
      expect(w.last, 'about');
    });
    test('round trip and checksum detection', () async {
      final ent = pattern(16, 77);
      final w = await Bip39.fromEntropy(ent);
      expect(await Bip39.toEntropy(w), ent);
      final bad = [...w]..[3] = w[3] == 'zoo' ? 'abandon' : 'zoo';
      await expectLater(Bip39.toEntropy(bad), throwsFormatException);
      await expectLater(Bip39.toEntropy([...w]..[0] = 'notaword'), throwsFormatException);
      await expectLater(Bip39.toEntropy(w.take(11).toList()), throwsFormatException);
    });
    test('same phrase restores the same identity (device replacement, 17A.2)', () async {
      final w = await Bip39.fromEntropy(pattern(16, 5));
      final r1 = await PersonRoot.fromPhrase(w), r2 = await PersonRoot.fromPhrase(w.map((x) => x.toUpperCase()).toList());
      expect(r1.publicKey, r2.publicKey);
    });
  });

  group('certificates and day keys', () {
    test('tampered certificate is rejected', () async {
      final root = await PersonRoot.fromEntropy(pattern(16, 1));
      final d = await DeviceKeys.fromSeed('d1', pattern(64, 2));
      final enc = (await DeviceCert.issue(root, d, person: 'a', platform: 'android', created: 1)).encode();
      for (final i in [10, enc.length ~/ 2, enc.length - 3]) {
        final t = Uint8List.fromList(enc)..[i] ^= 1;
        await expectLater(DeviceCert.decodeAndVerify(t), throwsA(anything));
      }
    });
    test('certificate signed by a different root does not carry the right root id', () async {
      final r1 = await PersonRoot.fromEntropy(pattern(16, 1)), r2 = await PersonRoot.fromEntropy(pattern(16, 2));
      final d = await DeviceKeys.fromSeed('d1', pattern(64, 2));
      final c = await DeviceCert.decodeAndVerify((await DeviceCert.issue(r2, d, person: 'b', platform: 'macos', created: 1)).encode());
      expect(await c.rootId(), isNot(await r1.rootId()));
    });
    test('day key verifies only against its own device certificate', () async {
      final root = await PersonRoot.fromEntropy(pattern(16, 1));
      final d1 = await DeviceKeys.fromSeed('d1', pattern(64, 2)), d2 = await DeviceKeys.fromSeed('d2', pattern(64, 3));
      final c1 = await DeviceCert.issue(root, d1, person: 'a', platform: 'macos', created: 1);
      final c2 = await DeviceCert.issue(root, d2, person: 'a', platform: 'macos', created: 1);
      final dk = await DayKey.sign(d1, 100, pattern(32, 9));
      expect(await dk.verify(c1), isTrue);
      expect(await dk.verify(c2), isFalse);
      final round = DayKey.decode(dk.encode());
      expect(await round.verify(c1), isTrue);
      final forged = DayKey(dk.deviceId, dk.day + 1, dk.publicKey, dk.signature);
      expect(await forged.verify(c1), isFalse);
    });
  });

  group('sessions and bundles', () {
    late Uint8List root;
    setUp(() async => root = await Prim.hkdf(pattern(32, 1), info: utf8.encode('t')));

    Future<Uint8List> seal(SendChain c, String text, {String pid = 'P', String s = 'A', String r = 'B'}) async {
      final k = await c.next();
      return Bundle.seal(messageKey: k.key, seq: k.seq, pid: pid, sender: s, recipient: r, records: utf8.encode(text));
    }

    test('in-order round trip, chain keys are single use', () async {
      final tx = await SendChain.start(root), rx = await RecvChain.start(root);
      final now = DateTime(2026, 12, 13);
      for (var i = 0; i < 20; i++) {
        final env = await seal(tx, 'message $i');
        final key = await rx.keyFor(Bundle.seqOf(env), now);
        expect(utf8.decode(await Bundle.open(messageKey: key, envelope: env, pid: 'P', sender: 'A', recipient: 'B')), 'message $i');
      }
      await expectLater(rx.keyFor(5, now), throwsA(isA<ChainException>()));    // replay
    });

    test('out-of-order delivery decrypts via skipped keys', () async {
      final tx = await SendChain.start(root), rx = await RecvChain.start(root);
      final now = DateTime(2026, 12, 13);
      final envs = [for (var i = 0; i < 6; i++) await seal(tx, 'm$i')];
      for (final i in [3, 0, 5, 1, 2, 4]) {
        final key = await rx.keyFor(Bundle.seqOf(envs[i]), now);
        expect(utf8.decode(await Bundle.open(messageKey: key, envelope: envs[i], pid: 'P', sender: 'A', recipient: 'B')), 'm$i');
      }
      expect(rx.skippedCount, 0);
    });

    test('skipped keys expire after 7 days and are capped at 2000', () async {
      final tx = await SendChain.start(root), rx = await RecvChain.start(root);
      final t0 = DateTime(2026, 12, 1);
      final envs = [for (var i = 0; i < 4; i++) await seal(tx, 'm$i')];
      await rx.keyFor(Bundle.seqOf(envs[3]), t0);
      expect(rx.skippedCount, 3);
      rx.prune(t0.add(const Duration(days: 8)));
      expect(rx.skippedCount, 0);
      await expectLater(rx.keyFor(1, t0), throwsA(isA<ChainException>()));
      await expectLater(rx.keyFor(rx.nextExpected + 2001, t0), throwsA(isA<ChainException>()));
    });

    test('any change to the envelope, pair, sender, recipient or sequence is rejected', () async {
      final tx = await SendChain.start(root), rx = await RecvChain.start(root);
      final env = await seal(tx, 'secret');
      final key = await rx.keyFor(1, DateTime(2026));
      Future<void> bad(Future<Uint8List> f) => expectLater(f, throwsA(anything));
      await bad(Bundle.open(messageKey: key, envelope: env, pid: 'X', sender: 'A', recipient: 'B'));
      await bad(Bundle.open(messageKey: key, envelope: env, pid: 'P', sender: 'C', recipient: 'B'));
      await bad(Bundle.open(messageKey: key, envelope: env, pid: 'P', sender: 'A', recipient: 'C'));
      for (final i in [0, 3, 9, 20, env.length - 1]) {
        final t = Uint8List.fromList(env)..[i] ^= 0x01;
        await bad(Bundle.open(messageKey: key, envelope: t, pid: 'P', sender: 'A', recipient: 'B'));
      }
      final wrongKey = Uint8List.fromList(key)..[0] ^= 1;
      await bad(Bundle.open(messageKey: wrongKey, envelope: env, pid: 'P', sender: 'A', recipient: 'B'));
    });

    test('ciphertext length reveals only a 64-byte bucket', () async {
      final tx = await SendChain.start(root);
      final sizes = <int>{};
      for (final t in ['a', 'hello', 'x' * 10]) {
        sizes.add((await seal(tx, t)).length);
      }
      expect(sizes.length, 1);
      expect((sizes.first - 9 - 16) % 64, 0);
      expect(Bundle.unpad(Bundle.pad(utf8.encode('abc'))), utf8.encode('abc'));
    });

    test('a large bundle compresses well and round trips', () async {
      final tx = await SendChain.start(root), rx = await RecvChain.start(root);
      final text = 'rotational motion ' * 4000;
      final env = await seal(tx, text);
      expect(env.length, lessThan(text.length ~/ 10));
      final out = await Bundle.open(messageKey: await rx.keyFor(1, DateTime(2026)), envelope: env, pid: 'P', sender: 'A', recipient: 'B');
      expect(utf8.decode(out), text);
    });

    test('daily re-key changes every key and both sides agree', () async {
      final a = await Prim.xGenerate(), b = await Prim.xGenerate();
      final sa = await Prim.xShared(a, await Prim.xPublic(b)), sb = await Prim.xShared(b, await Prim.xPublic(a));
      final n1 = await rekey(oldRoot: root, dayShared: sa, day: 1), n2 = await rekey(oldRoot: root, dayShared: sb, day: 1);
      expect(n1, n2);
      expect(n1, isNot(root));
      expect(await rekey(oldRoot: root, dayShared: sa, day: 2), isNot(n1));
    });
  });

  group('media', () {
    test('multi-chunk round trip, empty file, exact boundary', () async {
      final key = pattern(32, 3);
      for (final n in [0, 1, 65535, 65536, 65537, 200000]) {
        final plain = pattern(n, 4);
        final chunks = await MediaCipher.encrypt(key, 'b', plain);
        expect(chunks.length, n == 0 ? 1 : (n + 65535) ~/ 65536);
        expect(await MediaCipher.decrypt(key, 'b', chunks), plain);
      }
    });
    test('reordered, dropped, truncated-at-end or cross-file chunks are rejected', () async {
      final key = pattern(32, 3);
      final chunks = await MediaCipher.encrypt(key, 'b', pattern(200000, 4));
      await expectLater(MediaCipher.decrypt(key, 'b', [chunks[1], chunks[0], chunks[2], chunks[3]]), throwsA(anything));
      await expectLater(MediaCipher.decrypt(key, 'b', [chunks[0], chunks[2], chunks[3]]), throwsA(anything));
      await expectLater(MediaCipher.decrypt(key, 'b', chunks.take(3).toList()), throwsA(anything));
      await expectLater(MediaCipher.decrypt(key, 'other', chunks), throwsA(anything));
    });
  });

  group('PIN vault and signed counter (7.2a)', () {
    test('right PIN opens, wrong PIN, wrong device key and tampering do not', () async {
      final v = PinVault(memoryKiB: 1024, iterations: 1);
      final dk = pattern(32, 1), db = pattern(32, 2);
      final blob = await v.wrap(pin: '123456', deviceKey: dk, databaseKey: db, salt: pattern(16, 3), nonce: pattern(12, 4));
      expect(await v.unwrap(pin: '123456', deviceKey: dk, blob: blob), db);
      await expectLater(v.unwrap(pin: '123457', deviceKey: dk, blob: blob), throwsA(anything));
      await expectLater(v.unwrap(pin: '123456', deviceKey: pattern(32, 9), blob: blob), throwsA(anything));
      await expectLater(v.unwrap(pin: '123456', deviceKey: dk, blob: Uint8List.fromList(blob)..[blob.length - 2] ^= 1), throwsA(anything));
    });
    test('production Argon2id parameters (64 MB, 3 iterations) work and are measured', () async {
      final sw = Stopwatch()..start();
      final v = PinVault();
      final blob = await v.wrap(pin: '987654', deviceKey: pattern(32, 1), databaseKey: pattern(32, 2), salt: pattern(16, 3), nonce: pattern(12, 4));
      expect(await v.unwrap(pin: '987654', deviceKey: pattern(32, 1), blob: blob), pattern(32, 2));
      // ignore: avoid_print
      print('Argon2id 64MB x3 (pure Dart, wrap+unwrap): ${sw.elapsedMilliseconds} ms');
    }, timeout: const Timeout(Duration(minutes: 4)));
    test('counter: valid values round trip; edits, rollback of MAC, garbage and missing record all count as the limit', () async {
      final c = SignedCounter(pattern(32, 5));
      for (final n in [0, 1, 5]) {
        expect(await c.decode(await c.encode(n)), n);
      }
      final rec = await c.encode(2);
      expect(await c.decode(Uint8List.fromList(rec)..[11] = 0), SignedCounter.limit);         // edit the value (2 -> 0, rolling the counter back)
      expect(await c.decode(Uint8List.fromList(rec)..[rec.length - 1] ^= 1), SignedCounter.limit);
      expect(await c.decode([1, 2, 3]), SignedCounter.limit);
      expect(await c.decode(null), SignedCounter.limit);
      expect(await SignedCounter(pattern(32, 6)).decode(rec), SignedCounter.limit);           // different device key
      expect(SignedCounter.worse(2, 4), 4);
    });
  });
}

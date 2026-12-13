// Generates shared/vectors/*.json from fixed inputs. Run: dart run tool/gen_vectors.dart
// The Dart tests compare against these files, and tools/check_vectors.py re-derives them with an independent library.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:rankwise/crypto/bip39.dart';
import 'package:rankwise/crypto/bundle.dart';
import 'package:rankwise/crypto/identity.dart';
import 'package:rankwise/crypto/media.dart';
import 'package:rankwise/crypto/pin_vault.dart';
import 'package:rankwise/crypto/primitives.dart';
import 'package:rankwise/crypto/safety.dart';
import 'package:rankwise/crypto/session.dart';

Uint8List pattern(int n, int salt) => Uint8List.fromList([for (var i = 0; i < n; i++) (i * 7 + salt * 31 + (i >> 8)) & 0xff]);

void write(String name, Object json) {
  final f = File('../shared/vectors/$name.json');
  f.writeAsStringSync('${const JsonEncoder.withIndent('  ').convert(json)}\n');
  stdout.writeln('wrote ${f.path}');
}

Future<void> main() async {
  // 1. phrase -> root
  final entropyA = pattern(16, 1), entropyB = pattern(16, 2);
  final wordsA = await Bip39.fromEntropy(entropyA), wordsB = await Bip39.fromEntropy(entropyB);
  final rootA = await PersonRoot.fromEntropy(entropyA), rootB = await PersonRoot.fromEntropy(entropyB);
  final rootSeedA = await Prim.hkdf(entropyA, info: utf8.encode('rankwise-root-v1'));
  write('phrase_root', {
    'a': {'entropy': hex(entropyA), 'words': wordsA, 'rootSeed': hex(rootSeedA), 'rootPublic': hex(rootA.publicKey), 'rootId': await rootA.rootId()},
    'b': {'entropy': hex(entropyB), 'words': wordsB, 'rootPublic': hex(rootB.publicKey), 'rootId': await rootB.rootId()},
  });

  // 2. device certificate
  final seedD1 = pattern(64, 3), seedD2 = pattern(64, 4);
  final d1 = await DeviceKeys.fromSeed('dev-a1', seedD1), d2 = await DeviceKeys.fromSeed('dev-b1', seedD2);
  final cert = await DeviceCert.issue(rootA, d1, person: 'a', platform: 'macos', created: 1765584000000);
  write('device_cert', {
    'deviceSeed': hex(seedD1), 'deviceId': d1.deviceId, 'signPublic': hex(d1.signPublic), 'agreePublic': hex(d1.agreePublic),
    'person': 'a', 'platform': 'macos', 'created': 1765584000000, 'rootPublic': hex(rootA.publicKey),
    'certificate': hex(cert.encode()), 'signature': hex(cert.signature),
  });

  // 3. pair root, 4. day re-key, 5. chain
  const pid = 'pppppppppppppppppppppp';
  final shared = await Prim.xShared(d1.agreement, d2.agreePublic);
  final root0 = await pairRoot(staticShared: shared, pid: pid, sender: d1.deviceId, recipient: d2.deviceId);
  write('pair_root', {'pid': pid, 'sender': d1.deviceId, 'recipient': d2.deviceId, 'staticShared': hex(shared), 'root': hex(root0)});

  final dayA = await Prim.xFromSeed(pattern(32, 5)), dayB = await Prim.xFromSeed(pattern(32, 6));
  final dayShared = await Prim.xShared(dayA, await Prim.xPublic(dayB));
  final root1 = await rekey(oldRoot: root0, dayShared: dayShared, day: 20435);
  write('day_rekey', {'oldRoot': hex(root0), 'daySeedA': hex(pattern(32, 5)), 'daySeedB': hex(pattern(32, 6)), 'dayShared': hex(dayShared), 'day': 20435, 'newRoot': hex(root1)});

  final chain = await SendChain.start(root1);
  final keys = <String>[];
  for (var i = 0; i < 5; i++) {
    keys.add(hex((await chain.next()).key));
  }
  write('chain', {'root': hex(root1), 'messageKeys': keys});

  // 6. bundle
  final records = utf8.encode('{"id":"01HZXAMPLE","t":"hello","n":1}{"id":"01HZXAMPLF","t":"second message in the same bundle"}');
  final k3 = hex(await Prim.hmac(pattern(32, 9), [1]));
  final mk = unhex(k3);
  final env = await Bundle.seal(messageKey: mk, seq: 3, pid: pid, sender: 'dev-a1', recipient: 'dev-b1', records: records);
  write('bundle', {'messageKey': k3, 'seq': 3, 'pid': pid, 'sender': 'dev-a1', 'recipient': 'dev-b1', 'records': hex(records), 'envelope': hex(env)});

  // 7. media
  final mediaKey = pattern(32, 11), plain = pattern(150000, 12);
  final chunks = await MediaCipher.encrypt(mediaKey, 'blob-1', plain);
  write('media', {'key': hex(mediaKey), 'blobId': 'blob-1', 'plaintextSha256': hex(await Prim.sha256(plain)), 'plaintextLength': plain.length, 'chunkCount': chunks.length, 'chunks': [for (final c in chunks) hex(c)]});

  // 8. safety code
  final sc = await safetyCode(rootA.publicKey, rootB.publicKey);
  write('safety', {'rootA': hex(rootA.publicKey), 'rootB': hex(rootB.publicKey), 'emojis': sc.emojis, 'digits': sc.digits});

  // 9. pin vault (reduced Argon2 parameters so the vector is fast; production uses 64 MB x 3)
  final vault = PinVault(memoryKiB: 1024, iterations: 2);
  final blob = await vault.wrap(pin: '482913', deviceKey: pattern(32, 13), databaseKey: pattern(32, 14), salt: pattern(16, 15), nonce: pattern(12, 16));
  write('pin_vault', {'pin': '482913', 'deviceKey': hex(pattern(32, 13)), 'databaseKey': hex(pattern(32, 14)), 'salt': hex(pattern(16, 15)), 'nonce': hex(pattern(12, 16)), 'memoryKiB': 1024, 'iterations': 2, 'blob': hex(blob)});
}

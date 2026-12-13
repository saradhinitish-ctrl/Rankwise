import 'dart:convert';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import 'bip39.dart';
import 'bytes.dart';
import 'primitives.dart';

String hex(List<int> b) => b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
Uint8List unhex(String s) => Uint8List.fromList([for (var i = 0; i < s.length; i += 2) int.parse(s.substring(i, i + 2), radix: 16)]);

/// A person's root identity, derived from the 12-word recovery phrase (8.1).
class PersonRoot {
  PersonRoot._(this.keyPair, this.publicKey);
  final SimpleKeyPair keyPair;
  final Uint8List publicKey;

  /// 64 hex chars; the value the security rules store under /p/{pid}/R (9.3).
  Future<String> rootId() async => hex(await Prim.sha256(publicKey));

  static Future<PersonRoot> fromEntropy(List<int> entropy) async {
    final seed = await Prim.hkdf(entropy, info: utf8.encode('rankwise-root-v1'));
    final kp = await Prim.edFromSeed(seed);
    return PersonRoot._(kp, await Prim.edPublic(kp));
  }

  static Future<PersonRoot> fromPhrase(List<String> words) async => fromEntropy(await Bip39.toEntropy(words));

  Future<Uint8List> sign(List<int> message) => Prim.edSign(keyPair, message);
}

/// One physical device: an Ed25519 signing key and an X25519 agreement key (8.1).
class DeviceKeys {
  DeviceKeys._(this.deviceId, this.signing, this.signPublic, this.agreement, this.agreePublic);
  final String deviceId;
  final SimpleKeyPair signing;
  final Uint8List signPublic;
  final SimpleKeyPair agreement;
  final Uint8List agreePublic;

  /// [seed] is 64 bytes: 32 for signing, 32 for agreement. In the app it is random; tests pass a fixed one.
  static Future<DeviceKeys> fromSeed(String deviceId, List<int> seed) async {
    if (seed.length != 64) throw ArgumentError('device seed must be 64 bytes');
    final s = await Prim.edFromSeed(seed.sublist(0, 32));
    final a = await Prim.xFromSeed(seed.sublist(32));
    return DeviceKeys._(deviceId, s, await Prim.edPublic(s), a, await Prim.xPublic(a));
  }
}

/// {deviceId, person, platform, signing public key, X25519 public key, created} signed by the person root (8.1).
class DeviceCert {
  DeviceCert(this.deviceId, this.person, this.platform, this.signPublic, this.agreePublic, this.created, this.rootPublic, this.signature);
  final String deviceId, person, platform;
  final Uint8List signPublic, agreePublic, rootPublic, signature;
  final int created;

  static Uint8List _body(String deviceId, String person, String platform, List<int> sp, List<int> ap, int created) =>
      lp([utf8.encode(deviceId), utf8.encode(person), utf8.encode(platform), sp, ap, be64(created)]);

  static Future<DeviceCert> issue(PersonRoot root, DeviceKeys d, {required String person, required String platform, required int created}) async {
    final body = _body(d.deviceId, person, platform, d.signPublic, d.agreePublic, created);
    final sig = await root.sign(concat([utf8.encode('rankwise-cert-v1'), body]));
    return DeviceCert(d.deviceId, person, platform, d.signPublic, d.agreePublic, created, root.publicKey, sig);
  }

  Uint8List encode() => lp([
        _body(deviceId, person, platform, signPublic, agreePublic, created),
        rootPublic,
        signature,
      ]);

  /// Parses and verifies. Throws [FormatException] if malformed or the signature is wrong.
  static Future<DeviceCert> decodeAndVerify(List<int> data) async {
    final outer = unlp(data);
    if (outer.length != 3) throw const FormatException('bad certificate');
    final f = unlp(outer[0]);
    if (f.length != 6) throw const FormatException('bad certificate body');
    final ok = await Prim.edVerify(outer[1], concat([utf8.encode('rankwise-cert-v1'), outer[0]]), outer[2]);
    if (!ok) throw const FormatException('certificate signature invalid');
    return DeviceCert(utf8.decode(f[0]), utf8.decode(f[1]), utf8.decode(f[2]), u8(f[3]), u8(f[4]), ByteData.sublistView(u8(f[5])).getUint64(0), u8(outer[1]), u8(outer[2]));
  }

  Future<String> rootId() async => hex(await Prim.sha256(rootPublic));
}

/// Daily X25519 key, signed by the device's Ed25519 key (8.2). Replaced every 24 h.
class DayKey {
  DayKey(this.deviceId, this.day, this.publicKey, this.signature);
  final String deviceId;
  final int day;
  final Uint8List publicKey, signature;

  static Uint8List _msg(String deviceId, int day, List<int> pub) => concat([utf8.encode('rankwise-day-v1'), lp([utf8.encode(deviceId), be64(day), pub])]);

  static Future<DayKey> sign(DeviceKeys d, int day, List<int> dayPublic) async =>
      DayKey(d.deviceId, day, u8(dayPublic), await Prim.edSign(d.signing, _msg(d.deviceId, day, dayPublic)));

  Future<bool> verify(DeviceCert cert) async => cert.deviceId == deviceId && await Prim.edVerify(cert.signPublic, _msg(deviceId, day, publicKey), signature);

  Uint8List encode() => lp([utf8.encode(deviceId), be64(day), publicKey, signature]);

  static DayKey decode(List<int> data) {
    final f = unlp(data);
    if (f.length != 4) throw const FormatException('bad day key');
    return DayKey(utf8.decode(f[0]), ByteData.sublistView(u8(f[1])).getUint64(0), u8(f[2]), u8(f[3]));
  }
}

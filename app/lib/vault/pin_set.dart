import 'dart:convert';
import 'dart:typed_data';
import '../crypto/bytes.dart';
import '../crypto/primitives.dart';

enum PinKind { main, decoy, wipe, none }

class PinPolicyException implements Exception {
  PinPolicyException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// PIN rules (7.2): 6 to 10 digits; the wipe PIN must differ from your main PIN and the decoy PIN in at least 2 digits,
/// so a typo of the real PIN can never trigger it.
class PinPolicy {
  static void checkFormat(String pin) {
    if (!RegExp(r'^\d{6,10}$').hasMatch(pin)) throw PinPolicyException('A PIN is 6 to 10 digits.');
  }

  static int digitDifferences(String a, String b) {
    final n = a.length > b.length ? a.length : b.length;
    var d = 0;
    for (var i = 0; i < n; i++) {
      final x = i < a.length ? a[i] : '', y = i < b.length ? b[i] : '';
      if (x != y) d++;
    }
    return d;
  }

  static void validate({required String room, String? decoy, String? wipe}) {
    checkFormat(room);
    if (decoy != null) {
      checkFormat(decoy);
      if (decoy == room) throw PinPolicyException('The decoy PIN must differ from your main PIN.');
    }
    if (wipe != null) {
      checkFormat(wipe);
      if (digitDifferences(wipe, room) < 2) throw PinPolicyException('The wipe PIN must differ from your main PIN in at least 2 digits.');
      if (decoy != null && digitDifferences(wipe, decoy) < 2) throw PinPolicyException('The wipe PIN must differ from the decoy PIN in at least 2 digits.');
    }
  }
}

/// What is stored for the three PINs. Nothing here lets anyone read a PIN: one Argon2id stretch of whatever was typed
/// gives a master key; the Room blob opens only with your main PIN's master, and the decoy and wipe verifiers are
/// HMACs under their own PIN's master. Checking a typed value costs one stretch whatever the outcome (7.2a timing).
class PinSet {
  PinSet({required this.salt, required this.roomBlob, this.decoyVerifier, this.wipeVerifier});
  final Uint8List salt;
  final Uint8List roomBlob; // lp([nonce, sealed database key])
  final Uint8List? decoyVerifier, wipeVerifier;

  Uint8List encode() => lp([salt, roomBlob, decoyVerifier ?? Uint8List(0), wipeVerifier ?? Uint8List(0)]);
  static PinSet decode(List<int> b) {
    final f = unlp(b);
    return PinSet(salt: u8(f[0]), roomBlob: u8(f[1]), decoyVerifier: f[2].isEmpty ? null : u8(f[2]), wipeVerifier: f[3].isEmpty ? null : u8(f[3]));
  }
}

class PinCheck {
  PinCheck(this.kind, this.databaseKey);
  final PinKind kind;
  final Uint8List? databaseKey; // only for your main PIN
}

class PinEngine {
  PinEngine({this.memoryKiB = 65536, this.iterations = 3});
  final int memoryKiB, iterations;

  Future<Uint8List> _master(String pin, List<int> salt, List<int> deviceKey) async =>
      Prim.hkdf(concat([await Prim.argon2id(utf8.encode(pin), salt, memoryKiB: memoryKiB, iterations: iterations), deviceKey]), info: utf8.encode('rankwise-pin-master-v1'));

  Future<Uint8List> _label(List<int> master, String label) => Prim.hkdf(master, info: utf8.encode('rankwise-pin-$label'));

  /// Create the stored record for a set of PINs and a fresh 32-byte database key.
  Future<PinSet> create({required String room, String? decoy, String? wipe, required List<int> deviceKey, required List<int> databaseKey, required List<int> salt, required List<int> nonce}) async {
    PinPolicy.validate(room: room, decoy: decoy, wipe: wipe);
    final rk = await _label(await _master(room, salt, deviceKey), 'main');
    final sealed = await Prim.seal(rk, nonce, databaseKey, aad: utf8.encode('rankwise-dbkey'));
    Future<Uint8List?> ver(String? p, String label) async => p == null ? null : Prim.hmac(await _label(await _master(p, salt, deviceKey), label), utf8.encode(label));
    return PinSet(salt: u8(salt), roomBlob: lp([nonce, sealed]), decoyVerifier: await ver(decoy, 'decoy'), wipeVerifier: await ver(wipe, 'wipe'));
  }

  /// One stretch; all three comparisons always run so a Room, decoy, wipe or wrong value takes the same work.
  Future<PinCheck> check(String typed, PinSet set, List<int> deviceKey) async {
    final master = await _master(typed, set.salt, deviceKey);
    final rf = unlp(set.roomBlob);
    Uint8List? dbKey;
    try {
      dbKey = await Prim.open(await _label(master, 'main'), rf[0], rf[1], aad: utf8.encode('rankwise-dbkey'));
    } catch (_) {
      dbKey = null;
    }
    final decoyMac = await Prim.hmac(await _label(master, 'decoy'), utf8.encode('decoy'));
    final wipeMac = await Prim.hmac(await _label(master, 'wipe'), utf8.encode('wipe'));
    final isDecoy = set.decoyVerifier != null && constantTimeEquals(decoyMac, set.decoyVerifier!);
    final isWipe = set.wipeVerifier != null && constantTimeEquals(wipeMac, set.wipeVerifier!);
    if (dbKey != null) return PinCheck(PinKind.main, dbKey);
    if (isWipe) return PinCheck(PinKind.wipe, null);
    if (isDecoy) return PinCheck(PinKind.decoy, null);
    return PinCheck(PinKind.none, null);
  }
}

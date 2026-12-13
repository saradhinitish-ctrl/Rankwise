import 'dart:convert';
import 'dart:typed_data';
import 'bytes.dart';
import 'primitives.dart';

/// The PIN never gets stored. It is stretched with Argon2id (64 MB, 3 iterations, 1 lane) and mixed with a
/// device-bound key (Secure Enclave on Mac, Keystore on Android) to make the key that wraps the database key (7.2a, 13).
class PinVault {
  PinVault({this.memoryKiB = 65536, this.iterations = 3});
  final int memoryKiB, iterations;

  Future<Uint8List> _wrapKey(String pin, List<int> salt, List<int> deviceKey) async {
    final stretched = await Prim.argon2id(utf8.encode(pin), salt, memoryKiB: memoryKiB, iterations: iterations);
    return Prim.hkdf(concat([stretched, deviceKey]), info: utf8.encode('rankwise-wrap-v1'));
  }

  /// Returns lp([salt, nonce, sealedDatabaseKey]) to store on disk.
  Future<Uint8List> wrap({required String pin, required List<int> deviceKey, required List<int> databaseKey, required List<int> salt, required List<int> nonce}) async {
    final k = await _wrapKey(pin, salt, deviceKey);
    final sealed = await Prim.seal(k, nonce, databaseKey, aad: utf8.encode('rankwise-dbkey'));
    return lp([salt, nonce, sealed]);
  }

  /// Throws on a wrong PIN or a wrong device key. Callers treat any exception as "not the PIN".
  Future<Uint8List> unwrap({required String pin, required List<int> deviceKey, required List<int> blob}) async {
    final f = unlp(blob);
    if (f.length != 3) throw const FormatException('bad key blob');
    final k = await _wrapKey(pin, f[0], deviceKey);
    return Prim.open(k, f[1], f[2], aad: utf8.encode('rankwise-dbkey'));
  }
}

/// Wrong-PIN counter that cannot be edited or rolled back without the device key (7.2a): every value is MAC-signed;
/// a value that fails its check counts as the limit having been reached.
class SignedCounter {
  SignedCounter(this._deviceKey);
  final List<int> _deviceKey;
  static const limit = 6;

  Future<Uint8List> encode(int value) async => lp([be64(value), await Prim.hmac(_deviceKey, concat([utf8.encode('rankwise-ctr-v1'), be64(value)]))]);

  /// Returns the value, or [limit] if the record is missing fields or the MAC does not match.
  Future<int> decode(List<int>? record) async {
    if (record == null) return limit;
    try {
      final f = unlp(record);
      if (f.length != 2 || f[0].length != 8) return limit;
      final v = ByteData.sublistView(u8(f[0])).getUint64(0);
      final mac = await Prim.hmac(_deviceKey, concat([utf8.encode('rankwise-ctr-v1'), f[0]]));
      return constantTimeEquals(mac, f[1]) ? v : limit;
    } catch (_) {
      return limit;
    }
  }

  /// Higher of the Keychain copy and the settings-file copy wins (Mac, 7.2a).
  static int worse(int a, int b) => a > b ? a : b;
}

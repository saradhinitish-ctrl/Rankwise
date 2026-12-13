import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import 'bytes.dart';

/// Thin wrappers so every other file speaks plain bytes. All choices are fixed by the spec (section 8).
class Prim {
  static final _hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 32);
  static final _hmac = Hmac.sha256();
  static final _aead = Chacha20.poly1305Aead();
  static final _ed = Ed25519();
  static final _x = X25519();
  static final _sha = Sha256();

  static Future<Uint8List> hkdf(List<int> ikm, {List<int> salt = const [], List<int> info = const [], int length = 32}) async {
    final h = length == 32 ? _hkdf : Hkdf(hmac: Hmac.sha256(), outputLength: length);
    final k = await h.deriveKey(secretKey: SecretKey(ikm), nonce: salt, info: info);
    return u8(await k.extractBytes());
  }

  static Future<Uint8List> hmac(List<int> key, List<int> data) async => u8((await _hmac.calculateMac(data, secretKey: SecretKey(key))).bytes);

  static Future<Uint8List> sha256(List<int> data) async => u8((await _sha.hash(data)).bytes);

  /// ChaCha20-Poly1305. Returns ciphertext || 16-byte tag. Nonce is 12 bytes.
  static Future<Uint8List> seal(List<int> key, List<int> nonce, List<int> plain, {List<int> aad = const []}) async {
    final box = await _aead.encrypt(plain, secretKey: SecretKey(key), nonce: nonce, aad: aad);
    return concat([box.cipherText, box.mac.bytes]);
  }

  /// Throws [SecretBoxAuthenticationError] on any tampering (wrong key, nonce, aad or bytes).
  static Future<Uint8List> open(List<int> key, List<int> nonce, List<int> sealed, {List<int> aad = const []}) async {
    if (sealed.length < 16) throw const FormatException('sealed box too short');
    final ct = sealed.sublist(0, sealed.length - 16);
    final tag = sealed.sublist(sealed.length - 16);
    final out = await _aead.decrypt(SecretBox(ct, nonce: nonce, mac: Mac(tag)), secretKey: SecretKey(key), aad: aad);
    return u8(out);
  }

  // ---- Ed25519 ----
  static Future<SimpleKeyPair> edFromSeed(List<int> seed) => _ed.newKeyPairFromSeed(seed);
  static Future<Uint8List> edPublic(SimpleKeyPair kp) async => u8((await kp.extractPublicKey()).bytes);
  static Future<Uint8List> edSign(SimpleKeyPair kp, List<int> msg) async => u8((await _ed.sign(msg, keyPair: kp)).bytes);
  static Future<bool> edVerify(List<int> pub, List<int> msg, List<int> sig) =>
      _ed.verify(msg, signature: Signature(sig, publicKey: SimplePublicKey(pub, type: KeyPairType.ed25519)));

  // ---- X25519 ----
  static Future<SimpleKeyPair> xFromSeed(List<int> seed) => _x.newKeyPairFromSeed(seed);
  static Future<SimpleKeyPair> xGenerate() => _x.newKeyPair();
  static Future<Uint8List> xPublic(SimpleKeyPair kp) async => u8((await kp.extractPublicKey()).bytes);
  static Future<Uint8List> xShared(SimpleKeyPair mine, List<int> theirPublic) async {
    final s = await _x.sharedSecretKey(keyPair: mine, remotePublicKey: SimplePublicKey(theirPublic, type: KeyPairType.x25519));
    return u8(await s.extractBytes());
  }

  /// Argon2id with the spec's parameters: 64 MB, 3 iterations, 1 lane (7.2a).
  static Future<Uint8List> argon2id(List<int> password, List<int> salt, {int memoryKiB = 65536, int iterations = 3}) async {
    final a = Argon2id(parallelism: 1, memory: memoryKiB, iterations: iterations, hashLength: 32);
    final k = await a.deriveKey(secretKey: SecretKey(password), nonce: salt);
    return u8(await k.extractBytes());
  }
}

import 'dart:convert';
import 'dart:typed_data';
import 'bytes.dart';
import 'primitives.dart';

/// Media is encrypted once with a random 32-byte key, in 64 KB chunks (8.3). The key and plaintext hash travel
/// inside the (already end-to-end encrypted) message. The chunk index and total are bound into each chunk, so
/// chunks cannot be reordered, dropped from the end or mixed between files.
class MediaCipher {
  static const chunkSize = 64 * 1024;

  static Uint8List _nonce(int i) => concat([Uint8List(4), be64(i)]);
  static Uint8List _aad(String blobId, int i, int total) => lp([utf8.encode(blobId), be64(i), be64(total)]);

  static Future<List<Uint8List>> encrypt(List<int> key, String blobId, List<int> plain) async {
    final total = plain.isEmpty ? 1 : (plain.length + chunkSize - 1) ~/ chunkSize;
    final out = <Uint8List>[];
    for (var i = 0; i < total; i++) {
      final start = i * chunkSize;
      final end = start + chunkSize > plain.length ? plain.length : start + chunkSize;
      out.add(await Prim.seal(key, _nonce(i), plain.sublist(start, end), aad: _aad(blobId, i, total)));
    }
    return out;
  }

  static Future<Uint8List> decrypt(List<int> key, String blobId, List<List<int>> chunks) async {
    final out = BytesBuilder(copy: false);
    for (var i = 0; i < chunks.length; i++) {
      out.add(await Prim.open(key, _nonce(i), chunks[i], aad: _aad(blobId, i, chunks.length)));
    }
    return out.toBytes();
  }

  static Future<Uint8List> hash(List<int> plain) => Prim.sha256(plain);
}

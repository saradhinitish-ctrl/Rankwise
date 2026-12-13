import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../crypto/primitives.dart';
import '../vault/local_stores.dart' show randomBytes;
import 'thread.dart';

/// Thread state on disk, sealed with the database key (ChaCha20-Poly1305, fresh nonce per write, written atomically).
/// The file name and folder are neutral (13): `cache/s/t.bin`.
class SealedFileThreadStore implements ThreadStore {
  SealedFileThreadStore(this.file, this.key);
  final File file;
  final Uint8List key;
  bool _madeFolder = false;
  static const _aad = [0x72, 0x77, 0x74, 0x31]; // "rwt1"

  @override
  Future<String?> load() async {
    if (!await file.exists()) return null;
    final b = await file.readAsBytes();
    if (b.length < 12 + 16) return null;
    final plain = await Prim.open(key, b.sublist(0, 12), b.sublist(12), aad: _aad);
    return utf8.decode(plain);
  }

  @override
  Future<void> save(String json) async {
    final nonce = randomBytes(12);
    final sealed = await Prim.seal(key, nonce, utf8.encode(json), aad: _aad);
    // The folder is made at most once per store: a store still holding a save after a wipe never brings it back (17.2).
    if (!await file.parent.exists()) {
      if (_madeFolder) return;
      await file.parent.create(recursive: true);
    }
    _madeFolder = true;
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsBytes([...nonce, ...sealed], flush: true);
    await tmp.rename(file.path);
  }
}

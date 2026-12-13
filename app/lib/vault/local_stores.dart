import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'stores.dart';

/// Keychain (Mac, legacy file keychain so items outlive reinstall, label "Rankwise Settings") and Keystore-backed
/// encrypted storage (Android). Values are base64 inside the platform store.
class PlatformSecureStore implements SecureStore {
  PlatformSecureStore([FlutterSecureStorage? storage])
      : _s = storage ??
            const FlutterSecureStorage(
              mOptions: MacOsOptions(accountName: 'Rankwise Settings', usesDataProtectionKeychain: false),
            );
  final FlutterSecureStorage _s;

  @override
  Future<Uint8List?> read(String key) async {
    final v = await _s.read(key: key);
    return v == null ? null : base64Decode(v);
  }

  @override
  Future<void> write(String key, List<int> value) => _s.write(key: key, value: base64Encode(value));

  @override
  Future<void> delete(String key) => _s.delete(key: key);
}

/// The Practice settings file (`settings.bin`): a small key/value map, written atomically (temp file then rename).
class FileSettingsStore implements SettingsStore {
  FileSettingsStore(this.file);
  final File file;
  Map<String, String>? _cache;

  Future<Map<String, String>> _load() async {
    if (_cache != null) return _cache!;
    if (!await file.exists()) return _cache = {};
    try {
      return _cache = (jsonDecode(await file.readAsString()) as Map).cast<String, String>();
    } catch (_) {
      return _cache = {};
    }
  }

  Future<void> _save() async {
    await file.parent.create(recursive: true);
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(jsonEncode(_cache), flush: true);
    await tmp.rename(file.path);
  }

  @override
  Future<Uint8List?> read(String key) async {
    final v = (await _load())[key];
    return v == null ? null : base64Decode(v);
  }

  @override
  Future<void> write(String key, List<int> value) async {
    (await _load())[key] = base64Encode(value);
    await _save();
  }

  @override
  Future<void> delete(String key) async {
    (await _load()).remove(key);
    await _save();
  }
}

/// The private area's folder (`cache/s/` under the app support folder, neutral name; 13).
class FolderAreaData implements AreaData {
  FolderAreaData(this.dir);
  final Directory dir;

  @override
  Future<void> deleteAll() async {
    if (!await dir.exists()) return;
    // Overwrite small files before deleting; the database itself is already unreadable once its key is gone.
    await for (final e in dir.list(recursive: true)) {
      if (e is File) {
        try {
          final len = await e.length();
          if (len <= 1 << 20) await e.writeAsBytes(Uint8List(len), flush: true);
        } catch (_) {}
      }
    }
    try {
      await dir.delete(recursive: true);
    } on PathNotFoundException {
      // already gone
    }
  }
}

Uint8List randomBytes(int n) {
  final r = Random.secure();
  return Uint8List.fromList(List.generate(n, (_) => r.nextInt(256)));
}

import 'dart:typed_data';

/// Keychain (Mac) / Keystore-wrapped storage (Android). Labelled "Rankwise Settings" or "Rankwise Sync" on Mac (16, row 9).
abstract interface class SecureStore {
  Future<Uint8List?> read(String key);
  Future<void> write(String key, List<int> value);
  Future<void> delete(String key);
}

/// The Practice settings file. On Mac it is deleted with the app; the Keychain copy survives reinstall (7.2a).
abstract interface class SettingsStore {
  Future<Uint8List?> read(String key);
  Future<void> write(String key, List<int> value);
  Future<void> delete(String key);
}

/// Everything the Room keeps on disk: c.db, media, drafts, preferences, health log.
abstract interface class RoomData {
  Future<void> deleteAll();
}

/// Firebase side of a wipe.
abstract interface class WipeNetwork {
  /// Writes the signed command to /w/{pid} and every mailbox, then deletes /p/{pid} (17.2 steps 1 and 2). Throws if offline.
  Future<void> publish(Uint8List signedCommand);

  /// Reads /w/{pid}. Throws if offline.
  Future<bool> tombstoneExists();
}

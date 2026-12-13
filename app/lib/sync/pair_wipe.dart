import 'dart:convert';
import 'dart:typed_data';

import '../vault/stores.dart';
import 'auth.dart';
import 'firebase_config.dart';
import 'rtdb.dart';
import 'watch.dart';

/// The Firebase side of a wipe (17.2 steps 1 and 2, 17.5), from the watch record alone, so it works while the
/// area is locked: the wipe PIN and the wrong-PIN limit fire from Practice.
class PairWipeNetwork implements WipeNetwork {
  PairWipeNetwork(this.config, this.current);
  final FirebaseConfig config;

  /// The watch record as the app last knew it. Read before the wipe deletes it from the Keychain.
  final WatchRecord? Function() current;

  (Rtdb, FirebaseAuthClient)? _conn;
  String? _for;

  Rtdb? _db() {
    final w = current();
    if (w == null) return null;
    if (_conn == null || _for != '${w.pid}/${w.uid}') {
      _conn?.$1.close();
      final auth = FirebaseAuthClient(config)..restore(uid: w.uid, refreshToken: w.refreshToken);
      _conn = (Rtdb(config, auth), auth);
      _for = '${w.pid}/${w.uid}';
    }
    return _conn!.$1;
  }

  /// Tombstone and pair deletion in one atomic write. If another device already left a tombstone, only the
  /// deletion is needed (and may already have happened).
  @override
  Future<void> publish(Uint8List signedCommand) async {
    final w = current();
    final db = _db();
    if (w == null || db == null) return; // never paired: nothing to tell anyone
    try {
      await db.multi({'w/${w.pid}': base64.encode(signedCommand), 'p/${w.pid}': null});
    } on RtdbException {
      if (await db.get('w/${w.pid}') == null) rethrow;
      try {
        await db.delete('p/${w.pid}');
      } on RtdbException {
        // already gone
      }
    }
  }

  @override
  Future<bool> tombstoneExists() async {
    final w = current();
    final db = _db();
    if (w == null || db == null) return false;
    return await db.get('w/${w.pid}') != null;
  }

  /// Another device allowed a PIN reset for my person root, less than 30 minutes ago (17A.3).
  Future<bool> resetGranted() async {
    final w = current();
    final db = _db();
    if (w == null || db == null || w.rootId == null) return false;
    try {
      final g = await db.get('p/${w.pid}/e/${w.rootId}');
      return g is Map && g['u'] == w.uid && (g['t'] as num) > DateTime.now().subtract(const Duration(minutes: 30)).millisecondsSinceEpoch;
    } on RtdbException {
      return false;
    }
  }

  void close() => _conn?.$1.close();
}

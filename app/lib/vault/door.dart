import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import 'entry_gate.dart';
import 'local_stores.dart';
import 'pin_set.dart';
import 'stores.dart';
import 'wipe.dart';

/// Nothing to publish until a pair exists; the local wipe still runs.
class UnpairedNetwork implements WipeNetwork {
  @override
  Future<void> publish(Uint8List signedCommand) async {}
  @override
  Future<bool> tombstoneExists() async => false;
}

/// Assembles the entry gate from this device's real stores. Neutral name on purpose (7.1).
class Door {
  Door._(this.gate, this.secure, this.settings, this.privateDir, this.deviceKey);

  final EntryGate gate;
  final SecureStore secure;
  final SettingsStore settings;
  final Directory privateDir;
  final Uint8List deviceKey;

  static const deviceKeyName = 'deviceBinding';
  static const closedKeyName = 'syncMigrationDone';

  /// [supportDir] is the app support folder; the private area lives in `cache/s/` under it (13).
  static Future<Door> open({
    required Directory supportDir,
    required SecureStore secure,
    SettingsStore? settings,
    WipeNetwork? network,
    PinEngine? engine,
    Future<Uint8List> Function()? signWipeCommand,
    Future<bool> Function()? resetAllowed,
  }) async {
    final st = settings ?? FileSettingsStore(File(p.join(supportDir.path, 'settings.bin')));
    var dk = await secure.read(deviceKeyName);
    if (dk == null) {
      dk = randomBytes(32);
      await secure.write(deviceKeyName, dk);
    }
    final privateDir = Directory(p.join(supportDir.path, 'cache', 's'));
    final pinsRecord = await secure.read(EntryGate.pinsKey);
    final net = network ?? UnpairedNetwork();
    final wipe = WipeCoordinator(secure: secure, settings: st, room: FolderAreaData(privateDir), network: net, closedKey: closedKeyName);
    final gate = EntryGate(
      secure: secure,
      settings: st,
      deviceKey: dk,
      pins: pinsRecord == null ? null : PinSet.decode(pinsRecord),
      wipe: wipe,
      signWipeCommand: signWipeCommand ?? () async => Uint8List(0),
      engine: engine,
      networkCheck: network != null,
      resetAllowed: resetAllowed,
    );
    await gate.initialiseCounter();
    await wipe.publishPendingIfAny();
    return Door._(gate, secure, st, privateDir, dk);
  }

  Future<EntryOutcome> knock(String typed, {bool reset = false}) async {
    final o = await gate.submit(typed, reset: reset);
    final k = o.databaseKey;
    if (keepQuickKey && o.opensRoom && k != null) await secure.write(quickKeyName, k);
    return o;
  }

  /// Shift+Z on a desk (Kira's request): the database key is kept in the Keychain after the first correct PIN, so
  /// the area can open as a quarter panel without typing it. Anyone at the unlocked Mac who presses Shift+Z gets in;
  /// that is the trade Kira chose. Off on Android. Wipe, unlink and reset delete it with the other secrets.
  bool keepQuickKey = false;
  static const quickKeyName = 'quickKey';

  /// After a panic drop (Esc Esc, ⌘., volume-down twice, a shake, a shared screen) Shift+Z no longer opens the
  /// area until the PIN is typed again: whoever caused the panic can't just press it.
  Future<void> forgetQuickKey() => secure.delete(quickKeyName);

  /// The area opened without a PIN, or null when no PIN has opened it on this device yet (or after a wipe).
  Future<EntryOutcome?> quickOpen() async {
    if (!keepQuickKey || gate.pins == null || await gate.held()) return null;
    final k = await secure.read(quickKeyName);
    if (k == null || k.length != 32) return null;
    return EntryOutcome(showsCorrect: false, opensRoom: true, databaseKey: Uint8List.fromList(k));
  }

  /// Finishes a forgotten-PIN reset (17A.3) once the phrase checked out: the old area is erased, [newPin] becomes
  /// the PIN with a fresh database key, and the wrong-PIN counter goes back to 0. Returns the new key.
  Future<Uint8List> completeReset(String newPin, {PinEngine? engine}) async {
    await eraseLocal();
    final k = await setPins(room: newPin, engine: engine);
    await gate.clearCounter();
    return k;
  }

  /// Hold to erase (17.2): the full wipe from this device, then the app removes itself where it can (17.3).
  Future<void> eraseEverything() async {
    final cmd = await gate.signWipeCommand();
    await gate.wipe.run(cmd);
    await settings.write(removalKey, [1]);
  }

  /// Set when this install should remove itself (17.3); checked again at every launch until it is gone.
  static const removalKey = 'cacheCleanupPending';
  Future<bool> get removalPending async => (await settings.read(removalKey)) != null;
  Future<void> markRemoval() => settings.write(removalKey, [1]);

  /// This device was unlinked from another (10.3, 27.9): keys first, then the private folder. Practice is untouched
  /// and the device can be set up again later; nothing is published, the pair carries on without it.
  Future<void> eraseLocal() async {
    for (final k in WipeCoordinator.roomSecretKeys) {
      await secure.delete(k);
    }
    await secure.delete(EntryGate.pinsKey);
    gate.pins = null;
    await FolderAreaData(privateDir).deleteAll();
  }

  /// Adds, changes or removes the decoy PIN from inside the notes. [room] must be the real PIN (checked with one
  /// stretch); the database key, the salt and any wipe PIN stay as they are. Returns false for a wrong PIN.
  Future<bool> changeDecoy({required String room, String? decoy, PinEngine? engine}) async {
    final set = gate.pins;
    if (set == null) return false;
    final e = engine ?? PinEngine();
    final c = await e.check(room, set, deviceKey);
    if (c.kind != PinKind.main || c.databaseKey == null) return false;
    if (decoy != null) {
      PinPolicy.checkFormat(decoy);
      if (decoy == room) throw PinPolicyException('The decoy PIN must differ from your main PIN.');
    }
    final fresh = await e.create(room: room, decoy: decoy, deviceKey: deviceKey, databaseKey: c.databaseKey!, salt: set.salt, nonce: randomBytes(12));
    final next = PinSet(salt: fresh.salt, roomBlob: fresh.roomBlob, decoyVerifier: fresh.decoyVerifier, wipeVerifier: set.wipeVerifier);
    await secure.write(EntryGate.pinsKey, next.encode());
    gate.pins = next;
    return true;
  }

  /// Saves the PINs chosen on the first-run screen (and later in PIN settings) with a fresh database key.
  /// Pass the current [databaseKey] when changing PINs; a new one is made the first time. The key is only ever
  /// stored sealed under your main PIN.
  Future<Uint8List> setPins({required String room, String? decoy, String? wipe, Uint8List? databaseKey, PinEngine? engine}) async {
    final dbKey = databaseKey ?? randomBytes(32);
    final set = await (engine ?? PinEngine()).create(
        room: room, decoy: decoy, wipe: wipe, deviceKey: deviceKey, databaseKey: dbKey, salt: randomBytes(16), nonce: randomBytes(12));
    await secure.write(EntryGate.pinsKey, set.encode());
    gate.pins = set;
    if (keepQuickKey) await secure.write(quickKeyName, dbKey);
    return dbKey;
  }
}

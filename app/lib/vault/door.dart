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
    );
    await gate.initialiseCounter();
    await wipe.publishPendingIfAny();
    return Door._(gate, secure, st, privateDir, dk);
  }

  Future<EntryOutcome> knock(String typed) => gate.submit(typed);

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

  /// Saves the PINs chosen on the first-run screen (and later in PIN settings) with a fresh database key.
  /// Pass the current [databaseKey] when changing PINs; a new one is made the first time. The key is only ever
  /// stored sealed under your main PIN.
  Future<Uint8List> setPins({required String room, String? decoy, String? wipe, Uint8List? databaseKey, PinEngine? engine}) async {
    final dbKey = databaseKey ?? randomBytes(32);
    final set = await (engine ?? PinEngine()).create(
        room: room, decoy: decoy, wipe: wipe, deviceKey: deviceKey, databaseKey: dbKey, salt: randomBytes(16), nonce: randomBytes(12));
    await secure.write(EntryGate.pinsKey, set.encode());
    gate.pins = set;
    return dbKey;
  }
}

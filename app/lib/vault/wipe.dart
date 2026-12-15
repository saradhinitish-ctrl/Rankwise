import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import '../crypto/bytes.dart';
import '../crypto/identity.dart';
import '../crypto/primitives.dart';
import 'stores.dart';

/// A signed wipe command (8.3): {pid, issuedAt, issuerDevice} signed by the issuing device, verified against a
/// certificate of that pair before use.
class WipeCommand {
  WipeCommand(this.pid, this.issuedAt, this.issuer, this.signature);
  final String pid, issuer;
  final int issuedAt;
  final Uint8List signature;

  static Uint8List _msg(String pid, int at, String issuer) => concat([utf8.encode('rankwise-wipe-v1'), lp([utf8.encode(pid), be64(at), utf8.encode(issuer)])]);

  static Future<WipeCommand> sign(DeviceKeys d, String pid, int at) async => WipeCommand(pid, at, d.deviceId, await Prim.edSign(d.signing, _msg(pid, at, d.deviceId)));

  Uint8List encode() => lp([utf8.encode(pid), be64(issuedAt), utf8.encode(issuer), signature]);

  static WipeCommand decode(List<int> b) {
    final f = unlp(b);
    if (f.length != 4) throw const FormatException('bad wipe command');
    return WipeCommand(utf8.decode(f[0]), ByteData.sublistView(u8(f[1])).getUint64(0), utf8.decode(f[2]), u8(f[3]));
  }

  /// True only if the signature is valid for [cert] and the command is for [expectedPid].
  Future<bool> verify(DeviceCert cert, String expectedPid) async => pid == expectedPid && cert.deviceId == issuer && await Prim.edVerify(cert.signPublic, _msg(pid, issuedAt, issuer), signature);
}

/// What a wipe touches, in the order of 17.2. Practice data is never touched.
class WipeCoordinator {
  WipeCoordinator({required this.secure, required this.settings, required this.room, required this.network, required this.closedKey, this.networkTimeout = const Duration(milliseconds: 1500)});
  final SecureStore secure;
  final SettingsStore settings;
  final AreaData room;
  final WipeNetwork network;
  final Duration networkTimeout;
  final String closedKey; // neutral key, e.g. 'syncMigrationDone'
  static const pendingKey = 'pendingWipe';

  /// Names of every secret the Room owns; deleted first so the encrypted store is unreadable at once (crypto-shredding).
  static const roomSecretKeys = ['pins', 'wrapKey', 'deviceKeys', 'recovery', 'areaPrefs', 'syncState', 'quickKey'];

  bool _running = false;
  Future<void>? _shred;

  /// Keys first, then data, then the closed mark. Single-flight: the PIN path and the watch may both ask at once.
  Future<void> _shredOnce() => _shred ??= () async {
        for (final k in roomSecretKeys) {
          await secure.delete(k);
        }
        await room.deleteAll();
        await settings.write(closedKey, [2]);
      }();
  final List<String> log = []; // step names, for tests and the Health page (codes only)

  Future<bool> get isClosed async => (await settings.read(closedKey)) != null;

  /// Silent wipe: runs the same steps on the triggering device without removing the app (17.2 step 5 exception).
  /// [command] is already signed so nothing secret is needed after the keys are gone.
  Future<void> run(Uint8List command) async {
    if (_running) return;
    _running = true;
    try {
      // 1+2. Publish while the local shred starts; never wait on a slow network.
      final published = network.publish(command).timeout(networkTimeout).then((_) => true).catchError((_) => false);
      // 3. Keys first, then data.
      // 4. Permanent closed state.
      await _shredOnce();
      log.addAll(['keys', 'data']);
      await settings.delete(pendingKey);
      log.add('closed');
      if (!await published) {
        // Offline: keep the (public, signed) command so the next launch with a network publishes it.
        await settings.write(pendingKey, command);
        log.add('publish-pending');
      } else {
        log.add('published');
      }
    } finally {
      _running = false;
    }
  }

  /// Too many wrong PINs (Kira, 15 Dec): the same shred on this device only. Nothing is published, so every other
  /// device keeps the full history; this install's gesture goes dead like after any wipe (17.4). The device can be
  /// linked again after a reinstall.
  Future<void> runLocal() async {
    if (_running) return;
    _running = true;
    try {
      await _shredOnce();
      log.addAll(['keys', 'data', 'closed', 'local-only']);
    } finally {
      _running = false;
    }
  }

  Future<void> publishPendingIfAny() async {
    final c = await settings.read(pendingKey);
    if (c == null) return;
    try {
      await network.publish(c).timeout(const Duration(seconds: 10));
      await settings.delete(pendingKey);
      log.add('published-late');
    } catch (_) {}
  }

  /// 17.5: another device wiped. Verify the tombstone first; only then shred. Silent: the user sees nothing change.
  Future<bool> checkTombstoneAndWipe() async {
    if (await isClosed) return false;
    bool exists;
    try {
      exists = await network.tombstoneExists().timeout(const Duration(seconds: 2));
    } catch (_) {
      return false; // offline: the Room stays locked behind its PIN until a network is available
    }
    if (!exists) return false;
    await _shredOnce();
    log.add('tombstone-wipe');
    return true;
  }
}

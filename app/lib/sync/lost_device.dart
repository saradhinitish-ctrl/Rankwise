import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import '../crypto/bytes.dart';
import '../crypto/identity.dart';
import '../crypto/primitives.dart';
import 'rtdb.dart';

/// Lost device (Kira's kill switch, 15 Dec): from one of my devices I mark another of MY devices as lost.
///
/// * Hold: a signed record in that device's signal box `p/{pid}/s/{uid}`. The lost device reads it while locked
///   (it needs only its Firebase sign-in), checks that one of my own devices signed it, and from then on the main PIN
///   does not open the private area there and the quick key is gone, until I release it from another device.
/// * Erase: the existing unlink (`p/{pid}/k/{uid}` removed). The lost device's watch now notices that at once and
///   erases its own copy without a PIN.
///
/// Neither touches the conversation on any other device: nothing is written to the mailboxes or the history.
class HoldCommand {
  HoldCommand({required this.pid, required this.target, required this.on, required this.at, required this.issuerUid, required this.signature});
  final String pid, target, issuerUid;
  final bool on;
  final int at;
  final Uint8List signature;

  static Uint8List _msg(String pid, String target, bool on, int at, String issuerUid) =>
      concat([utf8.encode('rankwise-hold-v1'), lp([utf8.encode(pid), utf8.encode(target), [on ? 1 : 0], be64(at), utf8.encode(issuerUid)])]);

  static Future<HoldCommand> sign(DeviceKeys keys, {required String pid, required String target, required bool on, required int at, required String issuerUid}) async =>
      HoldCommand(pid: pid, target: target, on: on, at: at, issuerUid: issuerUid, signature: await Prim.edSign(keys.signing, _msg(pid, target, on, at, issuerUid)));

  /// Stored as a plain string: the record says only "held" or "released"; there is nothing private in it.
  String encode() => base64.encode(lp([utf8.encode('h1'), utf8.encode(pid), utf8.encode(target), [on ? 1 : 0], be64(at), utf8.encode(issuerUid), signature]));

  static HoldCommand? decode(Object? v) {
    if (v is! String) return null;
    try {
      final f = unlp(base64.decode(v));
      if (f.length != 7 || utf8.decode(f[0]) != 'h1') return null;
      return HoldCommand(
          pid: utf8.decode(f[1]), target: utf8.decode(f[2]), on: f[3].isNotEmpty && f[3][0] == 1, at: ByteData.sublistView(u8(f[4])).getUint64(0),
          issuerUid: utf8.decode(f[5]), signature: u8(f[6]));
    } catch (_) {
      return null;
    }
  }

  /// Valid only for this pair and this device, signed by [cert], and [cert] belongs to the same person ([rootId]).
  Future<bool> verify(DeviceCert cert, {required String pid, required String target, required String rootId}) async {
    if (this.pid != pid || this.target != target) return false;
    if (await cert.rootId() != rootId) return false;
    return Prim.edVerify(cert.signPublic, _msg(pid, target, on, at, issuerUid), signature);
  }
}

/// The hold state kept on the lost device: the newest command's time and whether it holds.
class HoldState {
  const HoldState(this.on, this.at);
  final bool on;
  final int at;
  static const free = HoldState(false, 0);

  Uint8List encode() => Uint8List.fromList([on ? 1 : 0, ...be64(at)]);
  static HoldState decode(List<int>? b) {
    if (b == null || b.length != 9) return free;
    return HoldState(b[0] == 1, ByteData.sublistView(Uint8List.fromList(b.sublist(1))).getUint64(0));
  }

  /// Settings key (neutral, 7.1).
  static const key = 'syncPause';
}

/// Reads this device's signal box and decides the hold. Runs on a locked device: no key that opens anything.
class LostDeviceCheck {
  LostDeviceCheck({required this.db, required this.pid, required this.uid, required this.rootId, required this.read, required this.write});
  final Rtdb db;
  final String pid, uid, rootId;
  final Future<HoldState> Function() read;
  final Future<void> Function(HoldState) write;

  /// Applies every valid command in [box] (newest wins, older ones never undo a newer one) and clears the box.
  /// Returns the state after, or null when nothing changed.
  Future<HoldState?> apply(Object? box) async {
    if (box is! Map || box.isEmpty) return null;
    var state = await this.read();
    final before = state;
    final certs = <String, DeviceCert?>{};
    final read = <Object?>[];
    for (final e in box.entries) {
      final c = HoldCommand.decode(e.value);
      if (c == null) continue; // not a hold record (the silent signal shares this box)
      read.add(e.key);
      if (c.target != uid || c.pid != pid) continue;
      final cert = certs[c.issuerUid] ??= await _cert(c.issuerUid);
      if (cert == null || !await c.verify(cert, pid: pid, target: uid, rootId: rootId)) continue;
      if (c.at > state.at) state = HoldState(c.on, c.at);
    }
    // Clear the hold records read, valid or not, so the box never grows.
    for (final k in read) {
      unawaited(db.delete('p/$pid/s/$uid/$k').catchError((_) {}));
    }
    if (state.on == before.on && state.at == before.at) return null;
    await write(state);
    return state;
  }

  Future<DeviceCert?> _cert(String issuerUid) async {
    try {
      final rec = await db.get('p/$pid/k/$issuerUid');
      if (rec is! Map) return null;
      return await DeviceCert.decodeAndVerify(base64.decode(rec['c'] as String));
    } catch (_) {
      return null;
    }
  }
}

/// Sends a hold or a release to one of my own devices.
Future<void> sendHold(Rtdb db, DeviceKeys keys, {required String pid, required String myUid, required String targetUid, required bool on, DateTime? now}) async {
  final c = await HoldCommand.sign(keys, pid: pid, target: targetUid, on: on, at: (now ?? DateTime.now()).millisecondsSinceEpoch, issuerUid: myUid);
  await db.put('p/$pid/s/$targetUid/${Rtdb.pushId(now)}', c.encode());
}

/// "That phone is theirs" (Kira, 16 Dec): the other person's phone joined as one of mine (it typed the own-device
/// code). From one of my devices I mark it; the next time that phone looks (its notes open, waiting), it checks that
/// one of my own devices signed the mark and switches itself to the other person, with no code. Shares the signal
/// box with holds and the silent signal; each reader skips the records that are not its own kind.
class SwitchCommand {
  SwitchCommand({required this.pid, required this.target, required this.at, required this.issuerUid, required this.signature});
  final String pid, target, issuerUid;
  final int at;
  final Uint8List signature;

  static Uint8List _msg(String pid, String target, int at, String issuerUid) =>
      concat([utf8.encode('rankwise-switch-v1'), lp([utf8.encode(pid), utf8.encode(target), be64(at), utf8.encode(issuerUid)])]);

  static Future<SwitchCommand> sign(DeviceKeys keys, {required String pid, required String target, required int at, required String issuerUid}) async =>
      SwitchCommand(pid: pid, target: target, at: at, issuerUid: issuerUid, signature: await Prim.edSign(keys.signing, _msg(pid, target, at, issuerUid)));

  String encode() => base64.encode(lp([utf8.encode('w1'), utf8.encode(pid), utf8.encode(target), be64(at), utf8.encode(issuerUid), signature]));

  static SwitchCommand? decode(Object? v) {
    if (v is! String) return null;
    try {
      final f = unlp(base64.decode(v));
      if (f.length != 6 || utf8.decode(f[0]) != 'w1') return null;
      return SwitchCommand(
          pid: utf8.decode(f[1]), target: utf8.decode(f[2]), at: ByteData.sublistView(u8(f[3])).getUint64(0), issuerUid: utf8.decode(f[4]), signature: u8(f[5]));
    } catch (_) {
      return null;
    }
  }

  Future<bool> verify(DeviceCert cert, {required String pid, required String target, required String rootId}) async {
    if (this.pid != pid || this.target != target) return false;
    if (await cert.rootId() != rootId) return false;
    return Prim.edVerify(cert.signPublic, _msg(pid, target, at, issuerUid), signature);
  }
}

Future<void> sendSwitch(Rtdb db, DeviceKeys keys, {required String pid, required String myUid, required String targetUid, DateTime? now}) async {
  final c = await SwitchCommand.sign(keys, pid: pid, target: targetUid, at: (now ?? DateTime.now()).millisecondsSinceEpoch, issuerUid: myUid);
  await db.put('p/$pid/s/$targetUid/${Rtdb.pushId(now)}', c.encode());
}

/// True when this device's signal box holds a valid switch mark signed by another of my own devices.
Future<bool> switchMarked(Rtdb db, {required String pid, required String uid, required String rootId}) async {
  final box = await db.get('p/$pid/s/$uid');
  if (box is! Map) return false;
  for (final v in box.values) {
    final c = SwitchCommand.decode(v);
    if (c == null || c.issuerUid == uid) continue;
    try {
      final rec = await db.get('p/$pid/k/${c.issuerUid}');
      if (rec is! Map) continue;
      final cert = await DeviceCert.decodeAndVerify(base64.decode(rec['c'] as String));
      if (await c.verify(cert, pid: pid, target: uid, rootId: rootId)) return true;
    } catch (_) {}
  }
  return false;
}

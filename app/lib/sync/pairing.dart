import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import '../crypto/bip39.dart';
import '../crypto/bytes.dart';
import '../crypto/identity.dart';
import '../crypto/primitives.dart';
import '../crypto/safety.dart';
import 'messenger.dart';
import 'rtdb.dart';


/// Devices each person may have linked at once (Kira's limit; the spec said 6, see REPORT.md).
const maxDevicesPerPerson = 3;

/// Invites last 21 days (10.1, changed at Kira's request from 10 minutes; see REPORT.md). Still single use.
const inviteLife = Duration(days: 21);

class PairingException implements Exception {
  PairingException(this.code);

  /// Short codes only, shown as plain sentences by the UI: bad-code, expired, full, taken, not-member.
  final String code;
  @override
  String toString() => 'PairingException($code)';
}

/// What this device knows about its pair. Kept sealed with the database key (13); never leaves the device.
class PairState {
  PairState({
    required this.pid,
    required this.rootEntropy,
    required this.deviceId,
    required this.deviceSeed,
    required this.uid,
    required this.name,
    required this.platform,
    this.consented = false,
    this.complete = false,
  });

  final String pid, deviceId, uid, name, platform;
  final Uint8List rootEntropy, deviceSeed;
  bool consented, complete;

  Map<String, Object?> toJson() => {
        'pid': pid, 'root': hex(rootEntropy), 'dev': deviceId, 'seed': hex(deviceSeed), 'uid': uid,
        'name': name, 'pl': platform, 'ok': consented, 'done': complete,
      };

  static PairState fromJson(Map<String, dynamic> j) => PairState(
        pid: j['pid'] as String, rootEntropy: unhex(j['root'] as String), deviceId: j['dev'] as String,
        deviceSeed: unhex(j['seed'] as String), uid: j['uid'] as String, name: j['name'] as String,
        platform: j['pl'] as String, consented: (j['ok'] as bool?) ?? false, complete: (j['done'] as bool?) ?? false,
      );

  Future<PersonRoot> root() => PersonRoot.fromEntropy(rootEntropy);
  Future<DeviceKeys> keys() => DeviceKeys.fromSeed(deviceId, deviceSeed);
  Future<List<String>> phrase() => Bip39.fromEntropy(rootEntropy);
}

/// One linked device as everyone in the pair sees it (10.2, 12B).
class Member {
  Member({required this.uid, required this.cert, required this.rootId, this.name, this.platform, this.version, this.consented = false, this.lastActive});
  final String uid, rootId;
  final DeviceCert cert;
  final String? name, platform, version;
  final bool consented;
  final DateTime? lastActive;

  Peer get peer => Peer(uid: uid, deviceId: cert.deviceId, agreePublic: cert.agreePublic);
}

/// Pairing the two people, linking more devices, unlinking (10.1 to 10.3, 27.9), on top of the security rules in
/// `shared/firebase/database.rules.json`: invites expire in 21 days, a join must name a live invite of this pair,
/// carry a certificate from one of the two person roots and bump the join counter, and a third root is refused.
class Pairing {
  Pairing(this.db, {required this.uid, Random? random, DateTime Function()? clock, this.argonMemoryKiB = 65536})
      : _rnd = random ?? Random.secure(),
        _now = clock ?? DateTime.now;

  final Rtdb db;
  final String uid;
  final Random _rnd;
  final DateTime Function() _now;

  /// Cost of stretching a link code (lowered only in tests).
  final int argonMemoryKiB;

  Uint8List _bytes(int n) => Uint8List.fromList([for (var i = 0; i < n; i++) _rnd.nextInt(256)]);
  String _pid() => [for (var i = 0; i < 22; i++) 'abcdefghijklmnopqrstuvwxyz0123456789'[_rnd.nextInt(36)]].join();
  String _deviceId() => 'd${[for (var i = 0; i < 12; i++) '0123456789abcdefghijklmnopqrstuvwxyz'[_rnd.nextInt(36)]].join()}';

  /// 16 digits, shown as 4 groups of 4 (10.1).
  String _code() => [for (var i = 0; i < 16; i++) _rnd.nextInt(10)].join();
  static String show(String code) => [for (var i = 0; i < 16; i += 4) code.substring(i, i + 4)].join(' ');
  static String? normalise(String typed) {
    final d = typed.replaceAll(RegExp(r'\D'), '');
    return d.length == 16 ? d : null;
  }

  int get _expiry => _now().add(inviteLife).millisecondsSinceEpoch;

  // ---------------------------------------------------------------- the two people (10.1)

  /// The first person starts a pair: makes their person root and this device, joins as slot a, and returns an invite.
  Future<(PairState, String)> start({required String name, required String platform}) async {
    final s = PairState(pid: _pid(), rootEntropy: _bytes(16), deviceId: _deviceId(), deviceSeed: _bytes(64), uid: uid, name: name, platform: platform);
    final code = _code();
    await db.put('i/$code', {'p': s.pid, 'e': _expiry});
    await _join(s, code, n: 1, slot: 'a');
    return (s, code);
  }

  /// A fresh invite for the other person while the pair is still forming.
  Future<String> invite(PairState s) async {
    final code = _code();
    await db.put('i/$code', {'p': s.pid, 'e': _expiry});
    return code;
  }

  /// The second person joins with the typed or scanned code, as slot b.
  Future<PairState> accept(String typed, {required String name, required String platform}) async {
    final (code, inv) = await _readInvite(typed);
    if (inv['x'] != null) throw PairingException('own-device-code');
    final s = PairState(pid: inv['p'] as String, rootEntropy: _bytes(16), deviceId: _deviceId(), deviceSeed: _bytes(64), uid: uid, name: name, platform: platform);
    await _joinAnyN(s, code, slot: 'b');
    return s;
  }

  /// A device that joined as the wrong person (the other person typed the own-device code) switches sides without
  /// any code being passed around: while still a member it makes an invite for the pair, leaves, and takes slot b
  /// with a fresh person root of its own. Refused once slot b is taken.
  Future<PairState> switchToOther(PairState old) async {
    final code = _code();
    await db.put('i/$code', {'p': old.pid, 'e': _expiry});
    await db.multi({'p/${old.pid}/k/$uid': null, 'p/${old.pid}/d/$uid': null});
    _rootIdCache = null;
    try {
      return await accept(code, name: old.name, platform: old.platform);
    } finally {
      try {
        await db.delete('i/$code');
      } on RtdbException {
        // left to expire
      }
    }
  }

  // ---------------------------------------------------------------- more of my devices (10.2)

  /// On a device I already use: an invite that carries my person root, sealed with the code. Refused at 3 devices.
  Future<String> linkInvite(PairState s) async {
    final mine = (await members(s)).where((m) => m.rootId == _rootIdCache).length;
    if (mine >= maxDevicesPerPerson) throw PairingException('full');
    final code = _code();
    final salt = _bytes(16), nonce = _bytes(12);
    final key = await _codeKey(code, salt);
    final sealed = await Prim.seal(key, nonce, s.rootEntropy, aad: utf8.encode('rankwise-link-v1|${s.pid}'));
    await db.put('i/$code', {'p': s.pid, 'e': _expiry, 'x': base64.encode(concat([salt, nonce, sealed]))});
    return code;
  }

  /// On the new device: "This is my device", then the code. Takes the root from the invite and joins with it.
  Future<PairState> linkThisDevice(String typed, {required String name, required String platform}) async {
    final (code, inv) = await _readInvite(typed);
    final x = inv['x'];
    if (x is! String) throw PairingException('not-own-device-code');
    final b = base64.decode(x);
    final pid = inv['p'] as String;
    final Uint8List entropy;
    try {
      entropy = await Prim.open(await _codeKey(code, b.sublist(0, 16)), b.sublist(16, 28), b.sublist(28), aad: utf8.encode('rankwise-link-v1|$pid'));
    } catch (_) {
      throw PairingException('bad-code');
    }
    final s = PairState(pid: pid, rootEntropy: entropy, deviceId: _deviceId(), deviceSeed: _bytes(64), uid: uid, name: name, platform: platform, consented: true, complete: true);
    await _joinAnyN(s, code);
    await db.delete('i/$code');
    await publishProfile(s, version: null);
    return s;
  }

  Future<Uint8List> _codeKey(String code, List<int> salt) => Prim.argon2id(utf8.encode(code), salt, memoryKiB: argonMemoryKiB, iterations: 3);

  // ---------------------------------------------------------------- joining

  String? _rootIdCache;

  Future<(String, Map)> _readInvite(String typed) async {
    final code = normalise(typed);
    if (code == null) throw PairingException('bad-code');
    final inv = await db.get('i/$code');
    if (inv is! Map) throw PairingException('bad-code');
    if ((inv['e'] as num) <= _now().millisecondsSinceEpoch) throw PairingException('expired');
    return (code, inv);
  }

  Future<void> _join(PairState s, String code, {required int n, String? slot}) async {
    final root = await s.root();
    final cert = await DeviceCert.issue(root, await s.keys(), person: slot ?? 'x', platform: s.platform, created: _now().millisecondsSinceEpoch);
    final rid = _rootIdCache = await root.rootId();
    await db.multi({
      'p/${s.pid}/k/$uid': {'c': base64.encode(cert.encode()), 'r': rid, 'i': code},
      'p/${s.pid}/n': n,
      if (slot != null) 'p/${s.pid}/R/$slot': rid,
    });
  }

  /// A joiner can't read the join counter before it is a member, so it tries the next values in turn; the rules
  /// accept exactly one. Twelve joins is the lifetime limit of a pair.
  Future<void> _joinAnyN(PairState s, String code, {String? slot}) async {
    for (var n = 1; n <= 12; n++) {
      try {
        await _join(s, code, n: n, slot: slot);
        return;
      } on RtdbException {
        continue;
      }
    }
    throw PairingException(slot == 'b' ? 'taken' : 'full');
  }

  // ---------------------------------------------------------------- reading the pair

  Future<String> rootId(PairState s) async => _rootIdCache ??= await (await s.root()).rootId();

  /// Every linked device with a valid certificate from one of the two person roots.
  Future<List<Member>> members(PairState s) async {
    await rootId(s);
    final dynamic k;
    try {
      k = await db.get('p/${s.pid}/k');
    } on RtdbException {
      throw PairingException('not-member');
    }
    if (k is! Map) throw PairingException('not-member');
    final roots = await db.get('p/${s.pid}/R');
    final allowed = roots is Map ? roots.values.cast<String>().toSet() : <String>{};
    final profiles = await db.get('p/${s.pid}/d');
    final out = <Member>[];
    for (final e in k.entries) {
      try {
        final cert = await DeviceCert.decodeAndVerify(base64.decode((e.value as Map)['c'] as String));
        final rid = await cert.rootId();
        if (rid != (e.value as Map)['r'] || !allowed.contains(rid)) continue;
        Map? prof;
        if (profiles is Map && profiles[e.key] is String) prof = jsonDecode(profiles[e.key] as String) as Map;
        out.add(Member(
          uid: e.key as String, cert: cert, rootId: rid,
          name: prof?['n'] as String?, platform: prof?['pl'] as String? ?? cert.platform, version: prof?['v'] as String?,
          consented: (prof?['ok'] as bool?) ?? false,
          lastActive: prof?['t'] is int ? DateTime.fromMillisecondsSinceEpoch(prof!['t'] as int) : null,
        ));
      } catch (_) {
        // A certificate that doesn't verify is ignored: nothing is ever sent to it.
      }
    }
    out.sort((a, b) => a.cert.created.compareTo(b.cert.created));
    return out;
  }

  /// The other person's root, once they have joined.
  Future<Uint8List?> theirRoot(PairState s) async {
    final mine = await rootId(s);
    for (final m in await members(s)) {
      if (m.rootId != mine) return m.cert.rootPublic;
    }
    return null;
  }

  /// True when this device's person started the pair (slot a).
  Future<bool> started(PairState s) async {
    final a = await db.get('p/${s.pid}/R/a');
    return a == await rootId(s);
  }

  /// 4 emojis and 12 digits, the same on both screens (10.1 step 3).
  Future<({List<String> emojis, String digits})?> safety(PairState s) async {
    final theirs = await theirRoot(s);
    if (theirs == null) return null;
    final mine = (await s.root()).publicKey;
    return safetyCode(mine, theirs);
  }

  /// Name, platform, version, consent and last active time, visible to both people (10.1 step 4, 12B).
  Future<void> publishProfile(PairState s, {String? version}) => db.put('p/${s.pid}/d/$uid', jsonEncode({
        'n': s.name, 'pl': s.platform, 'v': ?version, 'ok': s.consented, 't': _now().millisecondsSinceEpoch,
      }));

  Future<void> consent(PairState s, {String? version}) async {
    s.consented = true;
    await publishProfile(s, version: version);
  }

  /// Pairing finishes only once a device of each person has accepted the consent screen.
  Future<bool> bothConsented(PairState s) async {
    final ms = await members(s);
    final roots = ms.map((m) => m.rootId).toSet();
    if (roots.length != 2) return false;
    return roots.every((r) => ms.any((m) => m.rootId == r && m.consented));
  }

  // ---------------------------------------------------------------- restore (17A.2) and forgotten PIN (17A.3)

  /// Lets a recovery phrase alone find its pair: `q/{rootId} = pid`, written once by a member.
  Future<void> publishIndex(PairState s) async {
    final rid = await rootId(s);
    try {
      if (await db.get('q/$rid') == null) await db.put('q/$rid', s.pid);
    } on RtdbException {
      // already written (no overwrite), or offline: next time
    }
  }

  /// On a new device: the 12 words, then a request any linked device can approve. Returns the pending state;
  /// [restoreJoined] finishes once someone approved.
  Future<PairState> requestRestore(List<String> words, {required String name, required String platform}) async {
    final Uint8List entropy;
    try {
      entropy = await Bip39.toEntropy(words);
    } catch (_) {
      throw PairingException('bad-phrase');
    }
    final root = await PersonRoot.fromEntropy(entropy);
    final rid = await root.rootId();
    final pid = await db.get('q/$rid');
    if (pid is! String) throw PairingException('bad-phrase');
    final s = PairState(pid: pid, rootEntropy: entropy, deviceId: _deviceId(), deviceSeed: _bytes(64), uid: uid, name: name, platform: platform, consented: true, complete: true);
    final cert = await DeviceCert.issue(root, await s.keys(), person: 'x', platform: platform, created: _now().millisecondsSinceEpoch);
    try {
      await db.put('p/$pid/v/$uid', {'c': base64.encode(cert.encode()), 't': serverTimestamp, 'n': name});
    } on RtdbException {
      throw PairingException('pending'); // a request from this device is already waiting
    }
    return s;
  }

  /// Polled by the requester: once approved, takes the sealed invite and joins with the phrase's root.
  Future<bool> restoreJoined(PairState s) async {
    final a = await db.get('p/${s.pid}/v/$uid/a');
    if (a is! String) return false;
    final b = base64.decode(a);
    final keys = await s.keys();
    final shared = await Prim.xShared(keys.agreement, b.sublist(0, 32));
    final key = await Prim.hkdf(shared, info: utf8.encode('rankwise-restore-v1|${s.pid}|$uid'));
    final code = utf8.decode(await Prim.open(key, b.sublist(32, 44), b.sublist(44)));
    await _joinAnyN(s, code);
    await db.multi({'i/$code': null, 'p/${s.pid}/v/$uid': null});
    await publishProfile(s);
    await publishIndex(s);
    return true;
  }

  /// Requests waiting for approval whose certificate really comes from one of the two person roots.
  Future<List<({String uid, DeviceCert cert, String rootId, String name})>> restoreRequests(PairState s) async {
    final v = await db.get('p/${s.pid}/v');
    if (v is! Map) return const [];
    final roots = await db.get('p/${s.pid}/R');
    final allowed = roots is Map ? roots.values.cast<String>().toSet() : <String>{};
    final out = <({String uid, DeviceCert cert, String rootId, String name})>[];
    for (final e in v.entries) {
      final r = e.value;
      if (r is! Map || r['a'] != null) continue;
      try {
        final cert = await DeviceCert.decodeAndVerify(base64.decode(r['c'] as String));
        final rid = await cert.rootId();
        if (allowed.contains(rid)) out.add((uid: e.key as String, cert: cert, rootId: rid, name: (r['n'] as String?) ?? cert.platform));
      } catch (_) {}
    }
    return out;
  }

  /// One tap on any linked device of either person: a fresh invite, sealed so only the requesting device opens it.
  /// Refused when that person already has 3 devices: remove the lost one first.
  Future<void> approveRestore(PairState s, ({String uid, DeviceCert cert, String rootId, String name}) r, {String? replaceUid}) async {
    final ms = await members(s);
    final count = ms.where((m) => m.rootId == r.rootId && m.uid != replaceUid).length;
    if (count >= maxDevicesPerPerson) throw PairingException('full');
    if (replaceUid != null) await unlink(s, replaceUid);
    final code = _code();
    await db.put('i/$code', {'p': s.pid, 'e': _expiry});
    final eph = await Prim.xGenerate();
    final shared = await Prim.xShared(eph, r.cert.agreePublic);
    final key = await Prim.hkdf(shared, info: utf8.encode('rankwise-restore-v1|${s.pid}|${r.uid}'));
    final nonce = _bytes(12);
    final sealed = await Prim.seal(key, nonce, utf8.encode(code));
    await db.put('p/${s.pid}/v/${r.uid}/a', base64.encode(concat([await Prim.xPublic(eph), nonce, sealed])));
  }

  Future<void> declineRestore(PairState s, String requestUid) => db.delete('p/${s.pid}/v/$requestUid');

  /// "Reset PIN" for one of my devices (or theirs): the next restore of that person within 30 minutes is approved
  /// without a tap, and the old device is replaced.
  Future<void> grantReset(PairState s, Member forgotten) =>
      db.put('p/${s.pid}/e/${forgotten.rootId}', {'u': forgotten.uid, 't': serverTimestamp});

  /// Live grants: rootId -> the uid being replaced.
  Future<Map<String, String>> resetGrants(PairState s) async {
    final e = await db.get('p/${s.pid}/e');
    if (e is! Map) return const {};
    final now = _now().millisecondsSinceEpoch;
    return {
      for (final x in e.entries)
        if (x.value is Map && (x.value['t'] as num) > now - const Duration(minutes: 30).inMilliseconds) x.key as String: x.value['u'] as String,
    };
  }

  Future<void> clearGrant(PairState s, String rid) => db.delete('p/${s.pid}/e/$rid');

  // ---------------------------------------------------------------- unlinking (10.3, 27.9)

  /// Removes a device's certificate. From that moment it can read nothing of the pair, no one sends to it, and
  /// the next time it connects it finds itself gone and erases its copy ([stillMember]).
  Future<void> unlink(PairState s, String deviceUid) async {
    await db.multi({'p/${s.pid}/k/$deviceUid': null, 'p/${s.pid}/d/$deviceUid': null});
  }

  /// False once this device has been unlinked (the rules deny it the device list).
  Future<bool> stillMember(PairState s) async {
    try {
      final me = await db.get('p/${s.pid}/k/$uid');
      return me != null;
    } on RtdbException {
      return false;
    }
  }
}

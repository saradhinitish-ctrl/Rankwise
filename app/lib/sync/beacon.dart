import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../crypto/bytes.dart';
import '../crypto/primitives.dart';
import '../vault/local_stores.dart' show randomBytes;
import '../vault/stores.dart';
import 'rtdb.dart';

/// Silent SOS (Kira's pick, 15 Dec). A gesture on the Today page, which works while the private area is locked,
/// sends "I need you" and this device's live location to the other person's devices only.
///
/// While locked no key that opens the conversation is available, so each device keeps a small separate signal key
/// in the Keychain / Keystore (the [BeaconKit]) and gives it to the other person's devices, sealed, whenever it is
/// unlocked. The signal is sealed with that key and written to each of their devices' signal boxes
/// `p/{pid}/s/{uid}`; their locked devices ping as for a new line, and the details show only inside the private area.
/// The key opens nothing but these signals. My own devices are never sent anything.
class BeaconKit {
  BeaconKit({required this.pid, required this.uid, required this.deviceId, required this.key, required this.theirUids});
  final String pid, uid, deviceId;
  final Uint8List key;
  final List<String> theirUids;

  static const storeKey = 'syncBeacon'; // neutral (7.1)

  Uint8List encode() => utf8.encode(jsonEncode({'p': pid, 'u': uid, 'd': deviceId, 'k': base64.encode(key), 't': theirUids}));

  static BeaconKit? decode(List<int>? b) {
    if (b == null) return null;
    try {
      final j = jsonDecode(utf8.decode(b)) as Map<String, dynamic>;
      return BeaconKit(pid: j['p'] as String, uid: j['u'] as String, deviceId: j['d'] as String, key: base64.decode(j['k'] as String),
          theirUids: (j['t'] as List).cast<String>());
    } catch (_) {
      return null;
    }
  }

  /// Called at every unlock: keeps the key (or makes one), and refreshes who the other person's devices are.
  static Future<BeaconKit> ensure(SecureStore secure, {required String pid, required String uid, required String deviceId, required List<String> theirUids}) async {
    final old = decode(await secure.read(storeKey));
    final kit = BeaconKit(pid: pid, uid: uid, deviceId: deviceId, key: old != null && old.pid == pid && old.uid == uid ? old.key : randomBytes(32), theirUids: theirUids);
    if (old == null || !listEquals(old.encode(), kit.encode())) await secure.write(storeKey, kit.encode());
    return kit;
  }
}

/// One signal: on (with or without a place) or off ("I'm okay now").
class Beacon {
  Beacon({required this.on, required this.at, this.lat, this.lon, this.accuracy, this.from = ''});
  final bool on;
  final DateTime at;
  final double? lat, lon, accuracy;
  final String from; // the sending device id
  bool get hasPlace => lat != null && lon != null;

  Map<String, Object?> toJson() => {'on': on, 'at': at.millisecondsSinceEpoch, if (lat != null) 'la': lat, if (lon != null) 'lo': lon, if (accuracy != null) 'ac': accuracy};
  static Beacon fromJson(Map<String, dynamic> j, String from) => Beacon(
      on: j['on'] == true, at: DateTime.fromMillisecondsSinceEpoch(j['at'] as int), lat: (j['la'] as num?)?.toDouble(), lon: (j['lo'] as num?)?.toDouble(),
      accuracy: (j['ac'] as num?)?.toDouble(), from: from);

  Uri get mapLink => Uri.parse('https://maps.google.com/?q=${lat!.toStringAsFixed(6)},${lon!.toStringAsFixed(6)}');

  static const _prefix = 'b1.';
  static bool isBeacon(Object? v) => v is String && v.startsWith(_prefix);
  static const _aad = 'rankwise-beacon-v1';

  Future<String> seal(BeaconKit kit) async {
    final nonce = randomBytes(12);
    final ct = await Prim.seal(kit.key, nonce, utf8.encode(jsonEncode(toJson())), aad: utf8.encode('$_aad|${kit.pid}|${kit.deviceId}'));
    return _prefix + base64.encode(lp([utf8.encode(kit.deviceId), nonce, ct]));
  }

  /// Opens a record with the sender's key from [keys] (device id → key). Null if it isn't one or doesn't open.
  static Future<Beacon?> open(Object? v, String pid, Map<String, Uint8List> keys) async {
    if (!isBeacon(v)) return null;
    try {
      final f = unlp(base64.decode((v as String).substring(_prefix.length)));
      final from = utf8.decode(f[0]);
      final k = keys[from];
      if (k == null) return null;
      final plain = await Prim.open(k, f[1], f[2], aad: utf8.encode('$_aad|$pid|$from'));
      return fromJson(jsonDecode(utf8.decode(plain)) as Map<String, dynamic>, from);
    } catch (_) {
      return null;
    }
  }
}

/// A place: latitude, longitude, accuracy in metres.
typedef Place = ({double lat, double lon, double accuracy});

/// The sending side. Runs in the background part of the app, so it works from Practice with the area locked.
class BeaconSender {
  BeaconSender({required this.db, required this.kit, required this.place, this.every = const Duration(seconds: 30), this.lasts = const Duration(minutes: 30),
      DateTime Function()? clock})
      : _now = clock ?? DateTime.now;
  final Rtdb db;
  final BeaconKit kit;

  /// This device's place now, or null (no permission, no fix in time). Never blocks a signal.
  final Future<Place?> Function() place;
  final Duration every, lasts;
  final DateTime Function() _now;
  Timer? _timer;
  DateTime? _started;
  bool get active => _timer != null;

  /// Starts the signal, or stops it if it is on (the same gesture again).
  Future<bool> toggle() async {
    if (active) {
      await stop();
      return false;
    }
    await start();
    return true;
  }

  Future<void> start() async {
    _started = _now();
    _timer?.cancel();
    _timer = Timer.periodic(every, (_) {
      if (_now().difference(_started!) >= lasts) {
        unawaited(stop());
      } else {
        unawaited(_send(true).catchError((_) {}));
      }
    });
    await _send(true);
  }

  Future<void> stop() async {
    _timer?.cancel();
    _timer = null;
    await _send(false).catchError((_) {});
  }

  Future<void> _send(bool on) async {
    Place? p;
    if (on) {
      try {
        p = await place().timeout(const Duration(seconds: 10));
      } catch (_) {}
    }
    final rec = await Beacon(on: on, at: _now(), lat: p?.lat, lon: p?.lon, accuracy: p?.accuracy).seal(kit);
    await Future.wait([for (final u in kit.theirUids) db.put('p/${kit.pid}/s/$u/${Rtdb.pushId(_now())}', rec)]);
  }

  void dispose() => _timer?.cancel();
}

/// The receiving side, inside the private area: the newest signal from each of the other person's devices.
class BeaconInbox extends ChangeNotifier {
  BeaconInbox({required this.pid, required this.keys});
  final String pid;

  /// The other person's signal keys, by device id (kept sealed in the private area).
  final Map<String, Uint8List> keys;

  /// The current signal: the newest one, while it is on and not dismissed here.
  Beacon? current;
  DateTime? _dismissedAt;

  /// Reads a signal box snapshot. Returns the record keys to delete (opened signals).
  Future<List<String>> take(Object? box) async {
    if (box is! Map) return const [];
    final done = <String>[];
    Beacon? newest = current;
    for (final e in box.entries) {
      final b = await Beacon.open(e.value, pid, keys);
      if (b == null) continue;
      done.add(e.key as String);
      if (newest == null || b.at.isAfter(newest.at)) newest = b;
    }
    if (newest != null && !identical(newest, current)) {
      final keepPlace = current != null && current!.on && newest.on && !newest.hasPlace && current!.hasPlace;
      current = keepPlace
          ? Beacon(on: true, at: newest.at, lat: current!.lat, lon: current!.lon, accuracy: current!.accuracy, from: newest.from)
          : newest;
      notifyListeners();
    }
    return done;
  }

  /// What the banner shows: an on signal that came after the last dismissal.
  Beacon? get showing {
    final c = current;
    if (c == null || !c.on) return null;
    if (_dismissedAt != null && !c.at.isAfter(_dismissedAt!)) return null;
    return c;
  }

  void dismiss() {
    _dismissedAt = current?.at;
    notifyListeners();
  }
}

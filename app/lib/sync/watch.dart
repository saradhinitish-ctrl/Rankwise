import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import '../crypto/bytes.dart';
import '../crypto/identity.dart';
import 'rtdb.dart';

/// What a locked device keeps so it can announce new lines (14.4) and notice a wipe (17.5) without any key that
/// opens the conversation: its Firebase sign-in, the pair id, which devices are whose, and its ping settings.
/// Stored in the Keychain / Keystore under a neutral name; removed by every wipe and unlink.
class WatchRecord {
  WatchRecord({
    required this.uid,
    required this.refreshToken,
    required this.pid,
    this.theirDevices = const {},
    this.ownUids = const {},
    this.cue,
    this.pingHere = true,
    this.stay = false,
    this.rootId,
    this.wipe,
  });
  final String uid, refreshToken, pid;

  /// My person root id: a recovery phrase typed for a PIN reset must match it (17A.3).
  final String? rootId;

  /// A wipe command signed in advance by this device (17.2), so a silent wipe needs no unlocked key. It only says
  /// "this pair is over"; anyone who could use it could also type six wrong PINs.
  final Uint8List? wipe;

  /// Device ids of the other person's devices: only their bundles can ping.
  final Set<String> theirDevices;

  /// Firebase uids of my other devices: their read cursors clear pings here.
  final Set<String> ownUids;

  /// The cue term chosen in settings (14.2); null until chosen, and then nothing pings.
  final String? cue;
  final bool pingHere;

  /// Android only: keep the connection alive in the background, which makes Android show a small "running" notice.
  /// Off unless the person turns it on, so by default nothing is shown but pings from the other person.
  final bool stay;

  static const storeKey = 'syncState';

  WatchRecord copyWith({Set<String>? theirDevices, Set<String>? ownUids, String? cue, bool? pingHere, bool? stay, String? refreshToken}) => WatchRecord(
        rootId: rootId,
        wipe: wipe,
        uid: uid,
        refreshToken: refreshToken ?? this.refreshToken,
        pid: pid,
        theirDevices: theirDevices ?? this.theirDevices,
        ownUids: ownUids ?? this.ownUids,
        cue: cue ?? this.cue,
        pingHere: pingHere ?? this.pingHere,
        stay: stay ?? this.stay,
      );

  Uint8List encode() => Uint8List.fromList(utf8.encode(jsonEncode({
        'u': uid,
        'r': refreshToken,
        'p': pid,
        'd': theirDevices.toList()..sort(),
        'o': ownUids.toList()..sort(),
        if (cue != null) 'c': cue,
        'h': pingHere,
        if (stay) 's': true,
        if (rootId != null) 'm': rootId,
        if (wipe != null) 'x': base64.encode(wipe!),
      })));

  static WatchRecord? decode(List<int>? b) {
    if (b == null) return null;
    try {
      final j = jsonDecode(utf8.decode(b)) as Map<String, dynamic>;
      return WatchRecord(
        uid: j['u'] as String,
        refreshToken: j['r'] as String,
        pid: j['p'] as String,
        theirDevices: {...(j['d'] as List).cast<String>()},
        ownUids: {...(j['o'] as List).cast<String>()},
        cue: j['c'] as String?,
        pingHere: j['h'] as bool? ?? true,
        stay: j['s'] as bool? ?? false,
        rootId: j['m'] as String?,
        wipe: j['x'] == null ? null : base64.decode(j['x'] as String),
      );
    } catch (_) {
      return null;
    }
  }
}

/// Listens, without opening anything, to: this device's mailbox (a flagged bundle from the other person means a
/// new line), the read cursors of my other devices (I read it elsewhere), and the wipe tombstone.
class MailboxWatch {
  MailboxWatch({required this.db, required this.record, required this.onArrival, required this.onReadElsewhere, this.onTombstone, this.onUnlinked,
      this.onSignals, this.onFresh, this.onMailbox, this.pollEvery, this.memberCheckEvery = const Duration(seconds: 60), DateTime Function()? clock})
      : _now = clock ?? DateTime.now;

  final Rtdb db;
  WatchRecord record;
  final void Function(DateTime at) onArrival;
  final void Function() onReadElsewhere;
  final void Function()? onTombstone;

  /// The mailbox keys of the new flagged bundles from the other person (push ids, sortable by time). The desk card's
  /// turn mark uses them to tell new lines from ones it already showed after a relaunch.
  final void Function(List<String> keys)? onFresh;

  /// Besides the live stream, look at the mailbox this often (the Mac desk card asks for every 10 s, Kira's request), so
  /// a stream that died quietly (sleep, a network change) can't hold a new line back. Null: stream only.
  final Duration? pollEvery;

  /// Any change to this device's mailbox (a line arrived, or it was emptied after being read here).
  final void Function()? onMailbox;
  Timer? _poll;
  bool _polling = false;

  /// Lost device, erase (Kira's kill switch): another of my devices unlinked this one. Checked at start, whenever
  /// this device's entry changes, and every [memberCheckEvery]; the caller erases the private area, no PIN needed.
  final void Function()? onUnlinked;

  /// Lost device, hold: what is in this device's signal box `p/{pid}/s/{uid}`.
  final void Function(Object? box)? onSignals;
  final Duration memberCheckEvery;
  final DateTime Function() _now;
  Timer? _member;
  bool _unlinked = false;

  final List<StreamSubscription<dynamic>> _subs = [];
  final Set<String> _seen = {};

  /// Flagged bundles from a device not (yet) known as theirs, kept so they can still be announced once the member
  /// list shows that device is theirs (their first line from a new device, or the first after pairing).
  final Map<String, Object?> _quiet = {};
  bool _first = true;
  Map<String, String>? _cursors;

  void start() {
    // The member list, read and verified here too, so a locked device knows the other person's devices without
    // waiting for the private area to be opened (Kira: the desk card stayed coral until the app was opened).
    if (record.rootId != null) _subs.add(db.stream('p/${record.pid}/k').listen((_) => unawaited(refreshDevices())));
    _subs.add(db.stream('p/${record.pid}/m/${record.uid}').listen(_mailbox));
    _subs.add(db.stream('p/${record.pid}/c').listen(_readCursors));
    _subs.add(db.stream('w/${record.pid}').listen((v) {
      if (v != null) onTombstone?.call();
    }));
    if (onSignals != null) {
      _subs.add(db.stream('p/${record.pid}/s/${record.uid}').listen((v) {
        if (v is Map && v.isNotEmpty) onSignals!(v);
      }));
    }
    if (onUnlinked != null) {
      _subs.add(db.stream('p/${record.pid}/k/${record.uid}').listen((v) {
        if (v == null) unawaited(checkMember());
      }));
      unawaited(checkMember());
      _member = Timer.periodic(memberCheckEvery, (_) => unawaited(checkMember()));
    }
    final every = pollEvery;
    if (every != null) _poll = Timer.periodic(every, (_) => unawaited(poll()));
  }

  /// One look at the mailbox: its keys only (shallow), then just the bundles not seen yet. Shares the seen set with
  /// the stream, so a line is announced once whichever finds it first.
  Future<void> poll() async {
    if (_polling) return;
    _polling = true;
    try {
      final base = 'p/${record.pid}/m/${record.uid}';
      final keys = await db.get(base, query: const {'shallow': 'true'});
      if (keys is! Map) return;
      final fresh = <String>[];
      final got = <String, Object?>{};
      for (final k in keys.keys.cast<String>().toList()..sort()) {
        if (_seen.contains(k)) continue;
        final rec = await db.get('$base/$k');
        if (rec == null || !_seen.add(k)) continue;
        if (_pings(rec)) {
          fresh.add(k);
          got[k] = rec;
        } else if (rec is Map && rec['g'] == true) {
          _quiet[k] = rec;
        }
      }
      _announce(fresh, got);
    } catch (_) {
      // Offline or signed out for a moment: the next look, or the stream, catches up.
    } finally {
      _polling = false;
    }
  }

  /// Re-reads the pair's device certificates (public data, each verified against its signature and the pair's root
  /// list, as the unlocked app does) and updates whose devices are theirs and mine. Needs no conversation key.
  Future<void> refreshDevices() async {
    final mine = record.rootId;
    if (mine == null) return;
    try {
      final k = await db.get('p/${record.pid}/k');
      final roots = await db.get('p/${record.pid}/R');
      if (k is! Map) return;
      final allowed = roots is Map ? roots.values.cast<String>().toSet() : <String>{};
      final theirs = <String>{}, own = <String>{};
      for (final e in k.entries) {
        try {
          final cert = await DeviceCert.decodeAndVerify(base64.decode((e.value as Map)['c'] as String));
          final rid = await cert.rootId();
          if (rid != (e.value as Map)['r'] || !allowed.contains(rid)) continue;
          if (rid == mine) {
            if (e.key != record.uid) own.add(e.key as String);
          } else {
            theirs.add(cert.deviceId);
          }
        } catch (_) {
          // A certificate that doesn't verify is ignored.
        }
      }
      if (theirs.isEmpty && own.isEmpty) return;
      record = record.copyWith(theirDevices: {...record.theirDevices, ...theirs}, ownUids: {...record.ownUids, ...own});
      final fresh = <String>[];
      final got = <String, Object?>{};
      for (final e in _quiet.entries.toList()) {
        if (_pings(e.value)) {
          fresh.add(e.key);
          got[e.key] = e.value;
          _quiet.remove(e.key);
        }
      }
      _announce(fresh, got);
    } catch (_) {
      // Offline: the next change or restart tries again.
    }
  }

  /// Flagged bundles from the other person's devices still waiting in this device's mailbox, newer than [after]:
  /// their keys and server times only (for the Android widget's background check).
  Future<List<({String key, int t})>> waitingFromThem({String? after}) async {
    final base = 'p/${record.pid}/m/${record.uid}';
    final keys = await db.get(base, query: const {'shallow': 'true'});
    if (keys is! Map) return const [];
    final newer = [for (final k in keys.keys.cast<String>()) if (after == null || k.compareTo(after) > 0) k]..sort();
    final out = <({String key, int t})>[];
    for (final k in newer.length > 20 ? newer.sublist(newer.length - 20) : newer) {
      final rec = await db.get('$base/$k');
      if (_pings(rec) && rec is Map && rec['t'] is int) out.add((key: k, t: rec['t'] as int));
    }
    return out;
  }

  /// True if this device is still linked. An entry that is gone, or a read the rules now refuse, means it was
  /// unlinked; a network error means nothing.
  Future<bool> checkMember() async {
    if (_unlinked) return false;
    bool gone;
    try {
      gone = await db.get('p/${record.pid}/k/${record.uid}') == null;
    } on RtdbException catch (e) {
      // Only the rules' own refusal counts; an expired or bad token (also a 401) must never erase anything.
      gone = (e.status == 401 || e.status == 403) && e.body.toLowerCase().contains('permission denied');
    } catch (_) {
      return true;
    }
    if (!gone) return true;
    _unlinked = true;
    _member?.cancel();
    onUnlinked?.call();
    return false;
  }

  Future<void> stop() async {
    _member?.cancel();
    _poll?.cancel();
    _poll = null;
    for (final s in _subs) {
      await s.cancel();
    }
    _subs.clear();
  }

  void _mailbox(dynamic tree) {
    final fresh = <String>[];
    final got = <String, Object?>{};
    if (tree is Map) {
      for (final e in tree.entries) {
        final k = e.key as String;
        if (!_seen.add(k)) continue;
        if (_pings(e.value)) {
          fresh.add(k);
          got[k] = e.value;
        } else if (e.value is Map && (e.value as Map)['g'] == true) {
          _quiet[k] = e.value;
        }
      }
      _seen.removeWhere((k) => !tree.containsKey(k));
      _quiet.removeWhere((k, _) => !tree.containsKey(k));
    } else {
      _seen.clear();
      _quiet.clear();
    }
    // A launch with lines already waiting announces them once, like a burst.
    _announce(fresh, got);
    _first = false;
    onMailbox?.call();
  }

  bool get started => !_first;

  /// How long a heartbeat from one of my other devices counts as "in the notes right now". The open notes write
  /// one every 25 s (PresenceBeat), so a device that sleeps, locks or quits drops out within this.
  static const activeWindow = Duration(seconds: 60);

  /// New lines: the desk card hears at once; the ping only if none of my other devices has the notes in front of
  /// me right now (Kira, 15 Dec: no phone pings while chatting on the Mac).
  void _announce(List<String> fresh, Map<String, Object?> got) {
    if (fresh.isEmpty) return;
    onFresh?.call(fresh);
    var newest = 0;
    for (final r in got.values) {
      final t = r is Map ? r['t'] : null;
      if (t is int && t > newest) newest = t;
    }
    if (record.ownUids.isEmpty || newest == 0) {
      onArrival(_now());
      return;
    }
    final at = _now();
    unawaited(activeElsewhere(newest).then((busy) {
      if (!busy) onArrival(at);
    }));
  }

  /// True if one of my other devices had the notes open with its window active (presence 2 or 3) at server time
  /// [serverMs], by its heartbeat at `p/{pid}/o/{uid}`. Any doubt (offline, no node, an old beat) is false, so a
  /// ping is never swallowed when nobody is reading.
  Future<bool> activeElsewhere(int serverMs) async {
    try {
      final all = await db.get('p/${record.pid}/o');
      if (all is! Map) return false;
      for (final e in all.entries) {
        if (e.key == record.uid || !record.ownUids.contains(e.key)) continue;
        final v = e.value;
        if (v is! Map || v['s'] is! int || v['t'] is! int) continue;
        if ((v['s'] as int) >= 2 && (v['t'] as int) >= serverMs - activeWindow.inMilliseconds) return true;
      }
    } catch (_) {
      // Can't tell: ping.
    }
    return false;
  }

  bool _pings(dynamic rec) {
    if (rec is! Map || rec['g'] != true) return false;
    try {
      final f = unlp(base64.decode(rec['b'] as String));
      return record.theirDevices.contains(utf8.decode(f[0]));
    } catch (_) {
      return false;
    }
  }

  void _readCursors(dynamic tree) {
    final now = <String, String>{
      if (tree is Map)
        for (final e in tree.entries)
          if (record.ownUids.contains(e.key)) e.key as String: jsonEncode(e.value),
    };
    final before = _cursors;
    _cursors = now;
    if (before == null) return; // the first snapshot is the baseline
    for (final e in now.entries) {
      if (before[e.key] != e.value) {
        onReadElsewhere();
        return;
      }
    }
  }
}

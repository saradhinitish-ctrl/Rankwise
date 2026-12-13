import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../crypto/primitives.dart';
import '../sync/auth.dart';
import '../sync/firebase_config.dart';
import '../sync/messenger.dart';
import '../sync/ops_link.dart';
import '../sync/pairing.dart';
import '../sync/rtdb.dart';
import '../sync/store.dart';
import '../sync/watch.dart';
import '../vault/stores.dart';
import 'thread.dart';

/// A small file sealed with the database key (ChaCha20-Poly1305, fresh nonce per write, 13).
class SealedFile {
  SealedFile(this.file, this.key, this.label);
  final File file;
  final Uint8List key;
  final String label;

  Future<String?> read() async {
    if (!await file.exists()) return null;
    final b = await file.readAsBytes();
    if (b.length < 13) return null;
    try {
      return utf8.decode(await Prim.open(key, b.sublist(0, 12), b.sublist(12), aad: utf8.encode(label)));
    } catch (_) {
      return null;
    }
  }

  static final Map<String, Future<void>> _chains = {};
  static int _n = 0;

  /// Writes to one file happen one after another, each through its own temporary file.
  Future<void> write(String text) {
    final prev = _chains[file.path] ?? Future.value();
    final next = prev.catchError((_) {}).then((_) => _write(text));
    _chains[file.path] = next;
    return next;
  }

  Future<void> _write(String text) async {
    final r = Random.secure();
    final nonce = Uint8List.fromList([for (var i = 0; i < 12; i++) r.nextInt(256)]);
    final sealed = await Prim.seal(key, nonce, utf8.encode(text), aad: utf8.encode(label));
    await file.parent.create(recursive: true);
    final tmp = File('${file.path}.${_n++}.tmp');
    await tmp.writeAsBytes([...nonce, ...sealed], flush: true);
    await tmp.rename(file.path);
  }
}

class SealedThreadStore implements ThreadStore {
  SealedThreadStore(this.f);
  final SealedFile f;
  @override
  Future<String?> load() => f.read();
  @override
  Future<void> save(String json) => f.write(json);
}

/// Where this device is in pairing (10.1).
enum DeskStep { notConfigured, welcome, waiting, safety, consent, phrase, ready, removed }

/// Everything behind the private area once it is unlocked: pairing, the device list, and the live conversation.
class DeskSession extends ChangeNotifier {
  DeskSession({required this.dir, required this.key, required this.config, this.platform = 'macos', this.deviceName = 'This device', this.onRemoved,
      this.secure, this.onWatch, this.cueChoices = const []});

  final Directory dir;
  final Uint8List key;
  final FirebaseConfig? config;
  final String platform, deviceName;

  /// Called when another device unlinked this one: the caller erases the private area (10.3).
  final Future<void> Function()? onRemoved;

  /// Where the watch record lives (Keychain / Keystore), and who to tell when it changes (14.4).
  final SecureStore? secure;
  final void Function(WatchRecord)? onWatch;

  /// The cue terms offered in settings (from `shared/notifications.json`).
  final List<String> cueChoices;
  WatchRecord? watch;

  DeskStep step = DeskStep.welcome;
  PairState? state;
  String? code, error;
  ({List<String> emojis, String digits})? safety;
  List<Member> members = const [];
  Thread? thread;

  FirebaseAuthClient? _auth;
  Rtdb? _db;
  Pairing? _pairing;
  Messenger? _messenger;
  OpsLink? _link;
  Timer? _poll;
  bool _closed = false;

  SealedFile _file(String name) => SealedFile(File(p.join(dir.path, name)), key, name);

  Future<void> open() async {
    if (config == null) {
      step = DeskStep.notConfigured;
      notifyListeners();
      return;
    }
    final auth = _auth = FirebaseAuthClient(config!);
    final a = await _file('a.bin').read();
    if (a != null) {
      final j = jsonDecode(a) as Map<String, dynamic>;
      auth.restore(uid: j['u'] as String, refreshToken: j['r'] as String);
    }
    _db = Rtdb(config!, auth);
    final s = await _file('p.bin').read();
    if (s != null) state = PairState.fromJson(jsonDecode(s) as Map<String, dynamic>);
    if (state != null) {
      _pairing = Pairing(_db!, uid: state!.uid);
      final f = await _file('f.bin').read();
      step = f == null ? (state!.complete ? DeskStep.ready : DeskStep.waiting) : DeskStep.values.byName(f);
      if (step == DeskStep.ready) await _connect();
      _startPolling();
    }
    notifyListeners();
  }

  Future<Pairing> _signedIn() async {
    final auth = _auth!;
    if (auth.uid == null) {
      await auth.signUp();
      await _file('a.bin').write(jsonEncode({'u': auth.uid, 'r': auth.refreshToken}));
    }
    return _pairing ??= Pairing(_db!, uid: auth.uid!);
  }

  Future<void> _save() async {
    await _file('p.bin').write(jsonEncode(state!.toJson()));
    await _file('f.bin').write(step.name);
  }

  Future<void> _guard(Future<void> Function() f) async {
    error = null;
    try {
      await f();
    } on PairingException catch (e) {
      error = e.code;
    } on SocketException {
      error = 'offline';
    } on RtdbException {
      error = 'offline';
    } on AuthException {
      error = 'offline';
    }
    notifyListeners();
  }

  // ---------------------------------------------------------------- pairing (10.1, 10.2)

  Future<void> invite() => _guard(() async {
        final pr = await _signedIn();
        final (s, c) = await pr.start(name: deviceName, platform: platform);
        state = s;
        code = c;
        step = DeskStep.waiting;
        await _save();
        _startPolling();
      });

  Future<void> join(String typed) => _guard(() async {
        final pr = await _signedIn();
        state = await pr.accept(typed, name: deviceName, platform: platform);
        step = DeskStep.waiting;
        await _save();
        await _poll1();
        _startPolling();
      });

  Future<void> linkThis(String typed) => _guard(() async {
        final pr = await _signedIn();
        state = await pr.linkThisDevice(typed, name: deviceName, platform: platform);
        step = DeskStep.ready;
        await _save();
        await _connect();
        _startPolling();
      });

  void confirmSafety() {
    step = DeskStep.consent;
    unawaited(_save());
    notifyListeners();
  }

  Future<void> agree() => _guard(() async {
        await _pairing!.consent(state!);
        await _save();
        await _poll1();
      });

  Future<List<String>> phrase() => state!.phrase();

  Future<void> phraseWritten() => _guard(() async {
        state!.complete = true;
        step = DeskStep.ready;
        await _save();
        await _connect();
      });

  /// "Link a device": a 10-minute code for one more of my devices.
  Future<String?> linkCode() async {
    String? c;
    await _guard(() async => c = await _pairing!.linkInvite(state!));
    return c;
  }

  Future<void> unlink(String uid) => _guard(() async {
        await _pairing!.unlink(state!, uid);
        await _refresh();
      });

  void _startPolling() {
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(seconds: 3), (_) => _poll1());
  }

  /// Moves pairing forward and keeps the device list current: every 3 s while pairing, every 30 s after.
  Future<void> _poll1() async {
    if (_closed || state == null || _pairing == null) return;
    try {
      if (step == DeskStep.waiting) {
        safety = await _pairing!.safety(state!);
        if (safety != null) {
          step = DeskStep.safety;
          code = null;
          await _save();
        }
      } else if (step == DeskStep.consent && state!.consented) {
        if (await _pairing!.bothConsented(state!)) {
          step = DeskStep.phrase;
          await _save();
        }
      } else if (step == DeskStep.ready) {
        await _refresh();
        _poll?.cancel();
        _poll = Timer.periodic(const Duration(seconds: 30), (_) => _poll1());
      }
      safety ??= step.index >= DeskStep.safety.index ? await _pairing!.safety(state!) : null;
      notifyListeners();
    } catch (_) {
      // Offline: try again on the next tick.
    }
  }

  // ---------------------------------------------------------------- the conversation

  Future<void> _connect() async {
    if (_messenger != null) return;
    final s = state!;
    final pr = await _signedIn();
    final mine = await pr.rootId(s);
    members = await pr.members(s);
    final m = _messenger = Messenger(db: _db!, pid: s.pid, selfUid: s.uid, keys: await s.keys(), store: RecentIdStore(),
        peers: [for (final x in members) if (x.uid != s.uid) x.peer]);
    final l = _link = OpsLink(m, ownDevices: {for (final x in members) if (x.rootId == mine) x.cert.deviceId});
    final t = thread = Thread(link: l, store: SealedThreadStore(_file('t.bin')), deviceId: s.deviceId);
    l.thread = t;
    await t.restore();
    _readMark = t.readUpTo;
    t.addListener(_readMoved);
    m.start();
    await pr.publishProfile(s);
    await _saveWatch(mine);
    notifyListeners();
  }

  String? _readMark;

  /// The read cursor (spec 9: `c/{uid}`) holds only a time, never content. My other devices watch it to take
  /// back their pings once I have read here (14.3).
  void _readMoved() {
    final t = thread;
    if (t == null || t.readUpTo == _readMark) return;
    _readMark = t.readUpTo;
    final s = state!;
    unawaited(_db!.put('p/${s.pid}/c/${s.uid}', {'r': DateTime.now().millisecondsSinceEpoch, 't': serverTimestamp}).catchError((_) {}));
  }

  /// Keeps the watch record current: who the other person's devices are, which uids are mine, and the
  /// ping settings (kept across updates). A device pings by default when it is my first of its kind (14.3).
  Future<void> _saveWatch(String mine) async {
    final st = secure, s = state, auth = _auth;
    if (st == null || s == null || auth?.refreshToken == null) return;
    final old = WatchRecord.decode(await st.read(WatchRecord.storeKey));
    final myDevices = [for (final x in members) if (x.rootId == mine) x];
    final me = myDevices.where((x) => x.uid == s.uid).firstOrNull;
    final firstOfKind = me == null || !myDevices.any((x) => x.uid != s.uid && x.cert.platform == me.cert.platform && x.cert.created < me.cert.created);
    final w = WatchRecord(
      uid: s.uid,
      refreshToken: auth!.refreshToken!,
      pid: s.pid,
      theirDevices: {for (final x in members) if (x.rootId != mine) x.cert.deviceId},
      ownUids: {for (final x in myDevices) if (x.uid != s.uid) x.uid},
      cue: old?.cue,
      pingHere: old?.pingHere ?? firstOfKind,
    );
    if (old != null && listEquals(old.encode(), w.encode())) {
      watch = old;
      return;
    }
    watch = w;
    await st.write(WatchRecord.storeKey, w.encode());
    onWatch?.call(w);
  }

  /// Settings > Pings: the cue term (14.2) and "Ping on this device" (14.3).
  Future<void> setPingSettings({String? cue, bool? pingHere}) async {
    final w = watch;
    if (w == null) return;
    final n = watch = w.copyWith(cue: cue, pingHere: pingHere);
    await secure?.write(WatchRecord.storeKey, n.encode());
    onWatch?.call(n);
    notifyListeners();
  }

  /// New devices start receiving; unlinked ones stop; a new device of mine gets the history once.
  Future<void> _refresh() async {
    final s = state!;
    final pr = _pairing!;
    if (!await pr.stillMember(s)) {
      step = DeskStep.removed;
      _poll?.cancel();
      await _messenger?.stop();
      notifyListeners();
      await onRemoved?.call();
      return;
    }
    final mine = await pr.rootId(s);
    final now = await pr.members(s);
    final before = {for (final x in members) x.uid};
    members = now;
    final m = _messenger;
    if (m == null) return;
    m.peers
      ..clear()
      ..addAll([for (final x in now) if (x.uid != s.uid) x.peer]);
    _link!.ownDevices
      ..clear()
      ..addAll({for (final x in now) if (x.rootId == mine) x.cert.deviceId});
    for (final x in now) {
      if (!before.contains(x.uid) && x.rootId == mine && x.uid != s.uid && before.isNotEmpty) await _link!.sendHistory(x.peer);
    }
    await pr.publishProfile(s);
    await _saveWatch(mine);
    notifyListeners();
  }

  /// Re-reads the device list now instead of on the next 30 s tick.
  Future<void> refreshMembers() => _guard(_refresh);

  String get myRootId => members.isEmpty ? '' : members.firstWhere((m) => m.uid == state?.uid, orElse: () => members.first).rootId;

  @override
  void dispose() {
    _closed = true;
    _poll?.cancel();
    unawaited(_messenger?.stop());
    thread?.removeListener(_readMoved);
    thread?.dispose();
    _db?.close();
    _auth?.close();
    super.dispose();
  }
}

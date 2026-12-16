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
import '../sync/lost_device.dart' show sendHold, sendSwitch, switchMarked;
import '../sync/beacon.dart';
import '../sync/pairing.dart';
import '../crypto/identity.dart' show DeviceCert;
import '../sync/rtdb.dart';
import '../sync/store.dart';
import '../sync/watch.dart';
import '../vault/stores.dart';
import '../vault/wipe.dart' show WipeCommand;
import 'thread.dart';
import 'together.dart';
import 'keepsakes.dart';
import '../sync/presence_beat.dart';
import '../sync/signals.dart' show Presence;
import 'media.dart';
import 'media_kit.dart';
import 'shared_desk.dart';
import 'voice.dart';
import '../sync/blobs.dart';
import 'call.dart';
import '../health/health.dart';
import '../health/report.dart' show Labelled, label;
import '../ui/screens/settings.dart' show appVersion;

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
    // Never recreate the private folder: after a wipe a late save must leave nothing behind (17.2).
    if (!await file.parent.exists()) return;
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
enum DeskStep { notConfigured, welcome, waiting, safety, consent, phrase, ready, removed, restoring }

/// Everything behind the private area once it is unlocked: pairing, the device list, and the live conversation.
class DeskSession extends ChangeNotifier {
  DeskSession({required this.dir, required this.key, required this.config, this.platform = 'macos', this.deviceName = 'This device', this.onRemoved,
      this.secure, this.onWatch, this.cueChoices = const [], this.onEraseEverything, this.health, this.voicePlayer, this.voiceRecorder,
      this.pickFiles, this.exportFile, this.callMedia, this.onForecast, this.locate, this.changeDecoy});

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

  /// Hold to erase (17.1): wipes this pair everywhere. Provided by the app, which owns the keys and the door.
  final Future<void> Function()? onEraseEverything;
  WatchRecord? watch;

  /// Media (11.15, 11.16): how this platform plays, records, picks and exports. Null parts are simply not offered.
  final VoicePlayer Function()? voicePlayer;
  final VoiceRecorder Function(Directory dir)? voiceRecorder;
  final Future<List<Picked>> Function()? pickFiles;
  final Future<bool> Function(String name, Uint8List bytes)? exportFile;
  MediaKit? media;

  /// Decoy PIN from inside the notes: the real PIN to confirm, the new decoy (null removes it). False on a wrong PIN.
  final Future<bool> Function(String room, String? decoy)? changeDecoy;

  /// Calls (15): how this platform makes a call's media. Null means calls are not offered.
  final CallMedia Function()? callMedia;
  CallSession? call;

  /// This device's health recorder (24); its log is kept sealed in the private folder as `h.bin`.
  final Health? health;

  DeskStep step = DeskStep.welcome;
  PairState? state;
  String? code, error;

  /// While waiting with no code on screen: true if this device started the pair (the code was given out earlier and
  /// still works), false if it typed the other person's code, null until that is known.
  bool? starter;
  ({List<String> emojis, String digits})? safety;
  List<Member> members = const [];
  Thread? thread;

  /// Round 2: mood weather, good night, daily question, shared page, focus pulse and capture notices.
  Together? together;

  /// The other person's mood as a weather index for the Practice screen (null clears it). Only the index leaves.
  final void Function(int? weather)? onForecast;

  /// Where this device is (place letters). Null where location is not offered.
  final Future<(double, double)?> Function()? locate;
  /// The shared desk: rough-work board, study music and targets jar.
  SharedDesk? desk;
  /// Pulse, highlights, meetup countdown and sealed letters (Kira, 15 Dec), kept sealed in `k.bin`.
  Keepsakes? keepsakes;

  /// The lamp: whether the other person has their notes open (no words, 11.13 states).
  PresenceBeat? presence;

  FirebaseAuthClient? _auth;
  Rtdb? _db;
  Pairing? _pairing;
  Messenger? _messenger;
  OpsLink? _link;
  Timer? _poll;
  bool _closed = false;

  SealedFile _file(String name) => SealedFile(File(p.join(dir.path, name)), key, name);

  Future<void> open() async {
    final opening = Stopwatch()..start();
    if (config == null) {
      step = DeskStep.notConfigured;
      notifyListeners();
      return;
    }
    await dir.create(recursive: true);
    if (_closed) return;
    final auth = _auth = FirebaseAuthClient(config!);
    final a = await _file('a.bin').read();
    if (_closed) return;
    if (a != null) {
      final j = jsonDecode(a) as Map<String, dynamic>;
      auth.restore(uid: j['u'] as String, refreshToken: j['r'] as String);
    }
    _db = Rtdb(config!, auth);
    final s = await _file('p.bin').read();
    if (_closed) return;
    if (s != null) state = PairState.fromJson(jsonDecode(s) as Map<String, dynamic>);
    if (state != null) {
      _pairing = Pairing(_db!, uid: state!.uid);
      final f = await _file('f.bin').read();
      if (_closed) return;
      step = f == null ? (state!.complete ? DeskStep.ready : DeskStep.waiting) : DeskStep.values.byName(f);
      if (step == DeskStep.waiting) {
        final c = await _file('c.bin').read();
        if (_closed) return;
        code = (c == null || c.isEmpty) ? null : c;
        _chosenStart = await _file('st.bin').read() != null;
        if (_closed) return;
        final mk = await _file('mk.bin').read();
        if (mk != null) marked.addAll((jsonDecode(mk) as List).cast<String>());
        if (_closed) return;
      }
      if (step == DeskStep.ready) await _connect();
      if (_closed) return;
      _startPolling();
      if (step == DeskStep.waiting) unawaited(_poll1()); // don't leave the note blank for 3 s
    }
    health?.opened(opening.elapsed);
    notifyListeners();
  }

  Future<Pairing> _signedIn() async {
    final auth = _auth!;
    if (auth.uid == null) {
      await auth.signUp();
      if (_closed) throw PairingException('offline');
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
      _netOk();
    } on PairingException catch (e) {
      error = e.code;
    } on SocketException {
      error = 'offline';
      _netDown();
    } on RtdbException {
      error = 'offline';
      _netDown();
    } on AuthException {
      error = 'offline';
      _netDown();
    } on IOException {
      // TLS, HTTP and proxy failures: before, these escaped and left the screen with no message at all.
      error = 'offline';
      _netDown();
    } on TimeoutException {
      error = 'offline';
      _netDown();
    } catch (_) {
      error = 'failed';
    }
    if (!_closed) notifyListeners();
  }

  DateTime? _downSince;

  /// NET-001: amber while reconnecting under 2 minutes, red after (24.2).
  void _netDown() {
    final since = _downSince ??= DateTime.now();
    final d = DateTime.now().difference(since);
    health?.report(HCode.net001, level: d < const Duration(minutes: 2) ? Level.amber : Level.red, ctx: {'ms': d.inMilliseconds});
  }

  void _netOk() {
    _downSince = null;
    health?.ok(Part.firebase);
  }

  // ---------------------------------------------------------------- pairing (10.1, 10.2)

  bool _inviting = false;

  Future<void> invite() async {
    if (_closed || state != null || _inviting) return;
    _inviting = true;
    try {
      await _guard(() async {
        final pr = await _signedIn();
        if (_closed) return;
        final (s, c) = await pr.start(name: deviceName, platform: platform);
        if (_closed) return;
        // Once a code is issued, finish saving it even if the page locks during the write.
        final saveKey = Uint8List.fromList(key);
        Future<void> write(String name, String text) => SealedFile(File(p.join(dir.path, name)), saveKey, name).write(text);
        try {
          await write('c.bin', c);
          await write('st.bin', '1');
          await write('p.bin', jsonEncode(s.toJson()));
        } finally {
          saveKey.fillRange(0, saveKey.length, 0);
        }
        if (_closed) return;
        state = s;
        code = c;
        _chosenStart = true;
        step = DeskStep.waiting;
        _startPolling();
      });
    } finally {
      _inviting = false;
    }
  }

  Future<void> join(String typed) => _guard(() async {
        final pr = await _signedIn();
        state = await pr.accept(typed, name: deviceName, platform: platform);
        step = DeskStep.waiting;
        starter = false;
        await _save();
        await _poll1();
        _startPolling();
      });

  Future<void> linkThis(String typed) => _guard(() async {
        final pr = await _signedIn();
        state = await pr.linkThisDevice(typed, name: deviceName, platform: platform);
        // Same as my other device: the conversation opens only once the other person is in.
        final other = await pr.safety(state!);
        if (other == null) {
          step = DeskStep.waiting;
          starter = true;
          await _save();
          _startPolling();
          return;
        }
        step = DeskStep.ready;
        await _save();
        await _connect();
        _startPolling();
      });

  /// The one thing the other person does (Kira, 16 Dec): type the code. An own-device code (one made by "Link
  /// another of my devices") is told apart by the invite itself, so there is no box to tick.
  Future<void> enter(String typed) async {
    if (lonely) await _abandon();
    await join(typed);
    if (error == 'own-device-code') await linkThis(typed);
  }

  /// True once this device has chosen to start a pair itself (the hidden Start), rather than by the old one-tap
  /// start from the PIN screen.
  bool _chosenStart = false;

  /// A device alone in a pair that it started without choosing to: before 16 Dec, Continue on the PIN screen started
  /// a new pair, so the other person could end up showing a code instead of typing Kira's. Such a device shows only
  /// the space to type a code; typing one leaves the empty pair behind.
  bool get lonely =>
      step == DeskStep.waiting && !_chosenStart && state != null && members.length == 1 && members.single.uid == state!.uid;

  /// Hidden, behind a long press on "Waiting" (Kira, 16 Dec): the other person's phone joined as one of Kira's
  /// devices (it typed the own-device code). One tap there switches it to the other person, with no code, and the
  /// notes open on both sides. Only while waiting, so no open conversation is ever changed this way.
  bool _switching = false, _waitWatch = false;

  /// "That one is theirs", from one of my devices while waiting: marks another of my devices (the other person's
  /// phone that joined as mine) so it switches itself to the other person the next time it looks.
  Future<void> markTheirs(Member m) => _guard(() async {
        final s = state!;
        if (m.uid == s.uid || m.rootId != myRootId) return;
        await sendSwitch(_db!, await s.keys(), pid: s.pid, myUid: s.uid, targetUid: m.uid);
        marked.add(m.uid);
        // Remembered here, so reopening the notes still says "sent" (the mark itself waits on the server).
        await _file('mk.bin').write(jsonEncode(marked.toList()));
      });

  /// Removes one of my other devices while waiting (an unknown one that is not in use). It stops being a member at
  /// once, so it can read nothing more, and erases its own copy the next time it connects. Asks twice in the UI.
  Future<void> removeOwn(Member m) => _guard(() async {
        if (m.uid == state!.uid || m.rootId != myRootId || step != DeskStep.waiting) return;
        await _pairing!.unlink(state!, m.uid);
        marked.remove(m.uid);
        members = [for (final x in members) if (x.uid != m.uid) x];
      });

  /// Devices marked from here in this session (the note says "Done" beside them).
  final Set<String> marked = {};

  /// My other devices, while waiting (for "That one is theirs").
  List<Member> get otherOwn => step == DeskStep.waiting ? [for (final m in members) if (m.uid != state?.uid && m.rootId == myRootId) m] : const [];

  Future<void> switchSides() => _guard(() async {
        if (step != DeskStep.waiting || state == null) {
          _switching = false;
          return;
        }
        _poll?.cancel();
        final PairState s;
        try {
          s = await _pairing!.switchToOther(state!);
        } finally {
          _switching = false;
        }
        state = s;
        code = null;
        starter = false;
        members = const [];
        _chosenStart = true;
        await _file('c.bin').write('');
        await _save();
        await _poll1();
        _startPolling();
      });

  /// Hidden Start on a lonely device: keep this pair and show its code.
  Future<void> keepStart() async {
    _chosenStart = true;
    await _file('st.bin').write('1');
    notifyListeners();
  }

  Future<void> _abandon() async {
    _poll?.cancel();
    marked.clear();
    for (final n in ['p.bin', 'f.bin', 'c.bin', 'st.bin', 'mk.bin']) {
      final f = File(p.join(dir.path, n));
      if (await f.exists()) await f.delete();
    }
    state = null;
    code = null;
    starter = null;
    safety = null;
    members = const [];
    step = DeskStep.welcome;
  }

  /// "Restore with recovery phrase" (17A.2, 17A.3): asks the linked devices to let this one in.
  Future<void> restore(List<String> words) => _guard(() async {
        final pr = await _signedIn();
        state = await pr.requestRestore(words, name: deviceName, platform: platform);
        step = DeskStep.restoring;
        await _save();
        _startPolling();
      });

  /// Restore requests waiting for a tap on this device (shown as "Restore request from your new Mac").
  List<({String uid, DeviceCert cert, String rootId, String name})> requests = const [];
  final Set<String> _historyFor = {};
  bool _restored = false;

  Future<void> approve(({String uid, DeviceCert cert, String rootId, String name}) r) => _guard(() async {
        await _pairing!.approveRestore(state!, r);
        _historyFor.add(r.cert.deviceId);
        requests = [for (final x in requests) if (x.uid != r.uid) x];
      });

  Future<void> decline(String requestUid) => _guard(() async {
        await _pairing!.declineRestore(state!, requestUid);
        requests = [for (final x in requests) if (x.uid != requestUid) x];
      });

  /// Devices > the device > Reset PIN (17A.3): that person's next restore is let in without a tap.
  Future<void> resetPin(Member m) => _guard(() => _pairing!.grantReset(state!, m));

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

  @visibleForTesting
  Pairing? get pairing => _pairing;

  bool _finishing = false;

  Future<void> _finishPairing() async {
    if (_finishing) return;
    _finishing = true;
    try {
      await _finishPairingOnce();
    } finally {
      _finishing = false;
    }
  }

  Future<void> _finishPairingOnce() async {
    final s = state!;
    if (step == DeskStep.ready) return;
    if (!s.consented) await _pairing!.consent(s);
    s.complete = true;
    step = DeskStep.ready;
    code = null;
    await _save();
    await _file('c.bin').write('');
    await _connect();
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(seconds: 30), (_) => _poll1());
  }

  Future<void> phraseWritten() => _guard(() async {
        state!.complete = true;
        step = DeskStep.ready;
        await _save();
        await _connect();
      });

  /// "Link a device": a 21-day code for one more of my devices.
  Future<String?> linkCode() async {
    String? c;
    await _guard(() async => c = await _pairing!.linkInvite(state!));
    return c;
  }

  Future<void> unlink(String uid) => _guard(() async {
        await _pairing!.unlink(state!, uid);
        held.remove(uid);
        await _file('lost.bin').write(jsonEncode(held.toList()));
        await _refresh();
      });

  /// My devices I put on hold from this one (lost device). Remembered here only.
  final Set<String> held = {};

  /// Lost device, hold or release (Kira's kill switch): only for my own other devices. Nothing else changes: the
  /// device stays linked, and no device's history is touched.
  Future<void> hold(Member m, bool on) => _guard(() async {
        final s = state!;
        if (m.uid == s.uid || m.rootId != myRootId) return;
        await sendHold(_db!, await s.keys(), pid: s.pid, myUid: s.uid, targetUid: m.uid, on: on);
        on ? held.add(m.uid) : held.remove(m.uid);
        await _file('lost.bin').write(jsonEncode(held.toList()));
        notifyListeners();
      });

  Future<void> _loadHeld() async {
    final j = await _file('lost.bin').read();
    if (j != null) held.addAll((jsonDecode(j) as List).cast<String>());
  }

  void _startPolling() {
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(seconds: 3), (_) => _poll1());
  }

  /// Moves pairing forward and keeps the device list current: every 3 s while pairing, every 30 s after.
  Future<void> _poll1() async {
    if (_closed || state == null || _pairing == null) return;
    try {
      if (step == DeskStep.waiting || step == DeskStep.safety || step == DeskStep.consent || step == DeskStep.phrase) {
        // The moment the other person is in, both sides go straight to the conversation: no picture compare,
        // no agree screen, no word list (Kira's call, REPORT.md). Pairs left on those older screens finish too.
        safety = await _pairing!.safety(state!);
        if (safety != null) {
          await _finishPairing();
        } else if (step == DeskStep.waiting) {
          if (code == null) starter ??= await _pairing!.started(state!); // only to word the note; the code given out earlier is untouched
          members = await _pairing!.members(state!);
          // The background watch starts while waiting too, so a mark made from my other device can ping this one
          // (an ordinary-looking reminder) even with the app closed.
          if (!_waitWatch && members.any((m) => m.uid == state!.uid)) {
            _waitWatch = true;
            await _saveWatch(myRootId);
            // Tells my other devices this one is alive ("last seen" on their Waiting screen).
            await _pairing!.publishProfile(state!, version: appVersion);
          }
          // Marked as theirs from one of the devices this phone joined beside: switch sides, no code, no tap.
          if (!_switching && await switchMarked(_db!, pid: state!.pid, uid: state!.uid, rootId: myRootId)) {
            _switching = true;
            await switchSides();
            return;
          }
        }
      } else if (step == DeskStep.restoring) {
        if (await _pairing!.restoreJoined(state!)) {
          step = DeskStep.ready;
          _restored = true;
          await _save();
          await _connect();
          _poll?.cancel();
          _poll = Timer.periodic(const Duration(seconds: 30), (_) => _poll1());
        }
      } else if (step == DeskStep.ready) {
        await _refresh();
        _poll?.cancel();
        _poll = Timer.periodic(const Duration(seconds: 30), (_) => _poll1());
      }
      safety ??= step.index >= DeskStep.safety.index ? await _pairing!.safety(state!) : null;
      _netOk();
      notifyListeners();
    } catch (_) {
      // Offline: try again on the next tick.
      _netDown();
    }
  }

  // ---------------------------------------------------------------- the conversation

  Future<void> _connect() async {
    if (_messenger != null) return;
    final s = state!;
    final pr = await _signedIn();
    final mine = await pr.rootId(s);
    members = await pr.members(s);
    await _loadHeld();
    final m = _messenger = Messenger(db: _db!, pid: s.pid, selfUid: s.uid, keys: await s.keys(), store: RecentIdStore(),
        peers: [for (final x in members) if (x.uid != s.uid) x.peer]);
    final l = _link = OpsLink(m, ownDevices: {for (final x in members) if (x.rootId == mine) x.cert.deviceId})..acceptTheirHistory = _restored;
    final t = thread = Thread(link: l, store: SealedThreadStore(_file('t.bin')), deviceId: s.deviceId);
    l.thread = t;
    final g = together = Together(link: l.extra, store: SealedThreadStore(_file('g.bin')), deviceId: s.deviceId, seed: s.pid);
    g.onTheirMood = (m) => onForecast?.call(m?.index);
    // A screenshot or recording was tried on their side: a note in my timeline, kept on this device.
    g.onCapture = (n) => t.addLocalNote({'k': 'ss', 's': n.kind}, at: n.at);
    final ks = keepsakes = Keepsakes(send: t.queueOp, save: _file('k.bin').write, deviceId: s.deviceId);
    l.keepsakes = ks;
    await ks.restore(await _file('k.bin').read());
    if (_closed) return;
    _startPresence(s, mine);
    await _startHealth(m, l, s.deviceId);
    _startMedia(t, s);
    ks.onBlobs = (blobs) {
      final store = media?.store;
      if (store == null) return;
      for (final b in blobs) {
        unawaited(store.prefetch(b).catchError((_) => false));
      }
    };
    for (final x in ks.letters) {
      if (x.capsule) ks.onBlobs!(x.blobs); // anything an earlier unlock couldn't fetch (a no-op once kept here)
    }
    _startCalls(l, s);
    // The shared desk has its own file (b.bin); k.bin belongs to the keepsakes.
    final dk = desk = SharedDesk(deviceId: s.deviceId, send: t.queueOp, store: SealedThreadStore(_file('b.bin')));
    l.desk = dk;
    // Ops the conversation doesn't know go to both: each takes only its own kinds.
    t.onExtraOp = (op, {required own}) {
      ks.receive(op, own: own);
      dk.receive(op, own: own);
    };
    await dk.restore();
    await t.restore();
    await g.restore();
    t.sweep(); // disappearing lines go at every unlock and every minute (11.22)
    t.sendDue(); // and scheduled lines that came due while this device was locked go out (11.27)
    ks.releaseDue(); // and the keys of my letters whose day has come
    _sweeper = Timer.periodic(const Duration(seconds: 20), (_) {
      t.sweep();
      t.sendDue();
      ks.releaseDue();
    });
    _readMark = t.readUpTo;
    t.addListener(_readMoved);
    m.start();
    await _startBeacons(l, s, mine);
    await pr.publishProfile(s);
    await pr.publishIndex(s);
    await _saveWatch(mine);
    notifyListeners();
  }

  void _startPresence(PairState s, String mine) {
    final db = _db!;
    final b = presence = PresenceBeat(
      myUid: s.uid,
      isMine: (uid) => members.any((x) => x.uid == uid && x.rootId == mine),
      write: (state) => db.put('p/${s.pid}/o/${s.uid}', {'s': state, 't': {'.sv': 'timestamp'}}),
      read: () async => ((await db.get('p/${s.pid}/o')) as Map?)?.cast<String, Object?>(),
    );
    unawaited(b.start());
  }

  /// The notes window became active (true) or went to the background (false).
  void foreground(bool on) => presence?.set(on ? Presence.inChat : Presence.online);

  void _startCalls(OpsLink l, PairState s) {
    final make = callMedia;
    if (make == null) return;
    final c = call = CallSession(
      deviceId: s.deviceId,
      ownDevices: () => l.ownDevices,
      send: (signal, {to, ping = false}) => l.sendCall(signal, to: to, ping: ping),
      media: make,
      health: health,
    );
    c.onSummary = (x) {
      final how = switch (x.how) {
        CallEnd.missed => 'missed',
        CallEnd.declined || CallEnd.theyDeclined => x.mine ? 'busy' : 'declined',
        CallEnd.failed || CallEnd.noMedia => 'failed',
        _ => x.length == null ? 'missed' : 'done',
      };
      thread?.addCallNote(video: x.video, mine: x.mine, how: how, length: x.length, at: c.startedAt);
    };
    l.onCall = (signal, from, at) => unawaited(c.receive(signal, from: from, sentAt: at).catchError((_) {}));
  }

  /// Silent SOS: signals from the other person, newest first (shown as a strip over the notes).
  BeaconInbox? beacons;
  StreamSubscription<dynamic>? _beaconSub;

  Future<void> _startBeacons(OpsLink l, PairState s, String mine) async {
    final saved = await _file('bk.bin').read();
    final keys = <String, Uint8List>{
      if (saved != null)
        for (final e in (jsonDecode(saved) as Map<String, dynamic>).entries) e.key: base64.decode(e.value as String),
    };
    final inbox = beacons = BeaconInbox(pid: s.pid, keys: keys);
    l.onBeaconKey = (device, k) {
      if (!members.any((x) => x.cert.deviceId == device && x.rootId != myRootId)) return;
      final b = base64.decode(k);
      if (b.length != 32 || listEquals(keys[device], b)) return;
      keys[device] = b;
      unawaited(_file('bk.bin').write(jsonEncode({for (final e in keys.entries) e.key: base64.encode(e.value)})));
    };
    await _shareBeaconKey(mine);
    _beaconSub = _db!.stream('p/${s.pid}/s/${s.uid}').listen((box) async {
      for (final k in await inbox.take(box)) {
        unawaited(_db?.delete('p/${s.pid}/s/${s.uid}/$k').catchError((_) {}));
      }
    }, onError: (_) {});
  }

  /// Keeps my signal key (made once per device) and the other person's device list in the Keychain / Keystore, so
  /// the signal can go out from Practice while this area is locked; and gives the key to their devices.
  Future<void> _shareBeaconKey(String mine) async {
    final st = secure, s = state, l = _link;
    if (st == null || s == null || l == null) return;
    final kit = await BeaconKit.ensure(st, pid: s.pid, uid: s.uid, deviceId: s.deviceId, theirUids: [for (final x in members) if (x.rootId != mine) x.uid]);
    await l.sendBeaconKey(s.deviceId, base64.encode(kit.key)).catchError((_) {});
  }

  String? _readMark;
  Timer? _sweeper;
  Timer? _healthSave, _healthSend;
  DateTime? _healthSentAt;

  /// 24.3, 24.4: load the sealed log, mark what works, and share a summary with every linked device when it
  /// changes, at most every 5 minutes.
  Future<void> _startHealth(Messenger m, OpsLink l, String deviceId) async {
    final h = health;
    if (h == null) return;
    h.deviceId = deviceId;
    final saved = await _file('h.bin').read();
    if (saved != null) h.load(saved);
    m.health = h;
    l.onHealth = (o) {
      final d = DeviceHealth.fromWire(o);
      if (d != null && members.any((x) => x.cert.deviceId == d.deviceId)) h.receive(d);
    };
    for (final part in [Part.firebase, Part.delivery, Part.decryption, Part.order, Part.history, Part.database]) {
      h.ok(part);
    }
    h.addListener(_healthChanged);
    _healthChanged();
  }

  void _healthChanged() {
    if (_closed) return;
    _healthSave ??= Timer(const Duration(seconds: 10), () {
      _healthSave = null;
      final h = health;
      if (h != null && !_closed) unawaited(_file('h.bin').write(jsonEncode(h.toJson())).catchError((_) {}));
    });
    if (_healthSend != null) return;
    final last = _healthSentAt;
    final wait = last == null ? Duration.zero : const Duration(minutes: 5) - DateTime.now().difference(last);
    _healthSend = Timer(wait.isNegative ? Duration.zero : wait, () {
      _healthSend = null;
      final h = health, l = _link;
      if (h == null || l == null || _closed) return;
      _healthSentAt = DateTime.now();
      unawaited(l.sendHealth(h.snapshot().toWire()).catchError((_) {}));
    });
  }

  void _startMedia(Thread t, PairState s) {
    final make = voicePlayer;
    if (make == null) return;
    final relay = BlobRelay(_db!, pid: s.pid, uid: s.uid);
    final store = MediaStore(dir: dir, relay: relay, recipients: max(1, members.length - 1));
    media = MediaKit(store: store, thread: t, deck: VoiceDeck(player: make(), store: store, thread: t), pick: pickFiles, export: exportFile,
        recorder: voiceRecorder?.call(dir));
    t.openedElsewhere = (l) {
      for (final a in l.att) {
        unawaited(store.forget(a.blob));
      }
    };
    t.onGone = (l) {
      for (final a in l.att) {
        unawaited(store.forget(a.blob));
        if (l.mine) unawaited(relay.remove(a.blob).catchError((_) {}));
      }
    };
    unawaited(relay.sweep().catchError((_) {
      health?.report(HCode.med006, ctx: const {'p': 0});
      return 0;
    }));
  }

  /// The grid's columns (24.2): every linked device of both people, this one first.
  List<Labelled> healthDevices() {
    final h = health;
    if (h == null) return const [];
    final mine = myRootId;
    final me = h.snapshot();
    final rows = <({DeviceHealth d, bool mine})>[(d: me, mine: true)];
    for (final m in members) {
      if (m.cert.deviceId == me.deviceId) continue;
      final d = h.peers[m.cert.deviceId] ??
          DeviceHealth(deviceId: m.cert.deviceId, platform: m.platform ?? 'macos', version: m.version ?? '', at: m.lastActive ?? DateTime.now(), parts: const {});
      rows.add((d: d, mine: m.rootId == mine));
    }
    rows.sort((a, b) => a.mine == b.mine ? 0 : (a.mine ? -1 : 1));
    return label(rows);
  }

  /// The pair's id as a short hash (24.5: "random id hash only").
  Future<String> pairHash() async {
    final pid = state?.pid ?? '';
    final d = await Prim.sha256(utf8.encode('rankwise-health|$pid'));
    return [for (final b in d.take(8)) b.toRadixString(16).padLeft(2, '0')].join();
  }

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
      rootId: mine,
      wipe: old != null && old.pid == s.pid && old.wipe != null
          ? old.wipe
          : (await WipeCommand.sign(await s.keys(), s.pid, DateTime.now().millisecondsSinceEpoch)).encode(),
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
  Future<void> setPingSettings({String? cue, bool? pingHere, bool? stay}) async {
    final w = watch;
    if (w == null) return;
    final n = watch = w.copyWith(cue: cue, pingHere: pingHere, stay: stay);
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
    media?.store.recipients = max(1, now.length - 1);
    final m = _messenger;
    if (m == null) return;
    m.peers
      ..clear()
      ..addAll([for (final x in now) if (x.uid != s.uid) x.peer]);
    _link!.ownDevices
      ..clear()
      ..addAll({for (final x in now) if (x.rootId == mine) x.cert.deviceId});
    for (final x in now) {
      if (before.contains(x.uid) || x.uid == s.uid) continue;
      final approvedHere = _historyFor.remove(x.cert.deviceId);
      if (approvedHere || (x.rootId == mine && before.isNotEmpty)) await _link!.sendHistory(x.peer);
    }
    // Restore requests: let in at once when a Reset PIN grant covers them, else wait for a tap (17A).
    final grants = await pr.resetGrants(s);
    final waiting = await pr.restoreRequests(s);
    for (final r in waiting) {
      final old = grants[r.rootId];
      if (old == null) continue;
      try {
        await pr.approveRestore(s, r, replaceUid: old);
        await pr.clearGrant(s, r.rootId);
        _historyFor.add(r.cert.deviceId);
      } catch (_) {}
    }
    requests = [for (final r in waiting) if (!grants.containsKey(r.rootId)) r];
    if (now.any((x) => !before.contains(x.uid) && x.rootId != mine)) await _shareBeaconKey(mine);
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
    _sweeper?.cancel();
    unawaited(_beaconSub?.cancel());
    _healthSend?.cancel();
    _healthSave?.cancel();
    health?.removeListener(_healthChanged);
    // The lamp goes out on their side at once; the connection closes once that write is done (or 2 s passed).
    final pb = presence, db = _db, auth = _auth;
    final out = pb == null ? Future<void>.value() : pb.stop().timeout(const Duration(seconds: 2), onTimeout: () {});
    keepsakes?.dispose();
    call?.dispose(); // quick hide and lock end a call at once (15)
    media?.deck.dispose(); // lock and quick hide stop a playing voice note at once (11.16, leak row 24)
    unawaited(_messenger?.stop());
    thread?.removeListener(_readMoved);
    thread?.dispose();
    together?.dispose();
    desk?.dispose();
    unawaited(out.whenComplete(() {
      pb?.dispose();
      db?.close();
      auth?.close();
    }));
    super.dispose();
  }
}

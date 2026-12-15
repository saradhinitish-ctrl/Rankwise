import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../crypto/primitives.dart';
import 'media.dart' show Att;

/// A letter that stays sealed until a date (25.14, "open when"). The text is encrypted with a key of its own; the
/// key stays on the writer's devices and is released by whichever of them is awake once [openAt] passes, so not
/// even the reader's device can open it early.
class Letter {
  Letter({required this.id, required this.mine, required this.title, required this.openAt, required this.at, required this.sealed, required this.nonce, this.key, this.text,
      this.blobs = const []});
  final String id;
  final bool mine;
  final String title;
  final DateTime openAt, at;
  final Uint8List sealed, nonce;

  /// The letter's own key: mine from the start (and on my other devices), theirs only once released.
  Uint8List? key;

  /// The opened text, once [key] is known and it checked out.
  String? text;

  /// Time capsule (Kira, 15 Dec): photos and voice notes sealed in with the text. Their media keys are inside the
  /// sealed part, so they open only with the letter; [blobs] names the encrypted bytes in the clear so every device
  /// fetches them at once, before the relay's 7-day sweep, and can show them on the day.
  final List<String> blobs;
  List<Att> att = const [];
  bool get capsule => blobs.isNotEmpty;

  /// Mine: the key has gone out to the reader.
  bool released = false;

  /// Theirs: I've opened it here (it stays readable afterwards).
  bool read = false;

  bool sealedFor(DateTime now) => !mine && text == null;

  Map<String, Object?> toJson() => {
        'id': id, 'm': mine, 'ti': title, 'oa': openAt.millisecondsSinceEpoch, 'at': at.millisecondsSinceEpoch,
        'c': base64.encode(sealed), 'n': base64.encode(nonce), if (key != null) 'k': base64.encode(key!),
        if (released) 'rl': true, if (read) 'rd': true, if (blobs.isNotEmpty) 'bl': blobs,
      };

  static Letter fromJson(Map<String, dynamic> j) => Letter(
        id: j['id'] as String, mine: j['m'] as bool, title: j['ti'] as String,
        openAt: DateTime.fromMillisecondsSinceEpoch(j['oa'] as int), at: DateTime.fromMillisecondsSinceEpoch(j['at'] as int),
        sealed: base64.decode(j['c'] as String), nonce: base64.decode(j['n'] as String),
        key: j['k'] == null ? null : base64.decode(j['k'] as String), blobs: ((j['bl'] as List?) ?? const []).cast<String>())
    ..released = (j['rl'] as bool?) ?? false
    ..read = (j['rd'] as bool?) ?? false;
}

/// The next time you meet, dressed as a revision date. Last writer wins, for both people.
class Countdown {
  const Countdown({required this.label, required this.at});
  final String label;
  final DateTime at;

  /// Whole days left, counted by calendar day in local time: 0 on the day itself, negative after.
  int daysLeft(DateTime now) => DateTime(at.year, at.month, at.day).difference(DateTime(now.year, now.month, now.day)).inDays;
}

/// The quiet things between two people that aren't lines (Kira, 15 Dec): a study pulse ("thinking of you"),
/// highlights kept by both, the next meetup countdown, and letters sealed until a date.
///
/// Travels as thread ops (so it gets the thread's ordered, retried outbox and is idempotent by op id):
/// `pu` pulse, `hl` highlight, `cd` countdown, `lt` letter, `ltk` letter key released to the reader,
/// `lko` letter key to my own devices only, `ltx` a letter of mine taken back before it opened. Every op names the time it was made so late arrivals never win.
class Keepsakes extends ChangeNotifier {
  Keepsakes({required this.send, Future<void> Function(String json)? save, DateTime Function()? clock, this.deviceId = 'd'})
      : _save = save, // ignore: prefer_initializing_formals
        _now = clock ?? DateTime.now;

  /// Hands one op to the thread's outbox.
  final void Function(Map<String, Object?> op) send;
  final Future<void> Function(String json)? _save;
  final DateTime Function() _now;
  final String deviceId;

  /// Ops this store owns; anything else is not ours.
  static const kinds = {'pu', 'hl', 'cd', 'lt', 'ltk', 'lko', 'ltx'};

  /// Ops that only go to my own devices.
  static const ownOnly = {'lko'};

  int _seq = 0;
  String _newId() => '$deviceId-k${_now().microsecondsSinceEpoch.toRadixString(36)}-${(_seq++).toRadixString(36)}-${Random().nextInt(1 << 30).toRadixString(36)}';

  // ---------------------------------------------------------------- pulse

  /// Their pulses I haven't looked at yet, and when the last one came.
  int pulsesWaiting = 0;
  DateTime? lastPulseIn, lastPulseOut;

  /// Pulses either way today, for the little streak count.
  final List<int> _pulseLog = [];

  /// Bumped on every pulse that arrives, so the view can play its glow once per pulse.
  final ValueNotifier<int> arrived = ValueNotifier(0);

  /// Sending is limited to one every [pulseGap] so a nervous double tap is one pulse.
  static const pulseGap = Duration(seconds: 3);

  bool pulse() {
    final now = _now();
    if (lastPulseOut != null && now.difference(lastPulseOut!) < pulseGap) return false;
    lastPulseOut = now;
    _logPulse(now);
    send({'o': 'pu', 'at': now.millisecondsSinceEpoch});
    _changed();
    return true;
  }

  void _logPulse(DateTime t) {
    _pulseLog.add(t.millisecondsSinceEpoch);
    final cut = _now().subtract(const Duration(days: 2)).millisecondsSinceEpoch;
    _pulseLog.removeWhere((x) => x < cut);
  }

  int pulsesToday() {
    final n = _now();
    final d0 = DateTime(n.year, n.month, n.day).millisecondsSinceEpoch;
    return _pulseLog.where((x) => x >= d0).length;
  }

  /// The view showed the waiting pulses.
  void seenPulses() {
    if (pulsesWaiting == 0) return;
    pulsesWaiting = 0;
    _changed();
  }

  // ---------------------------------------------------------------- highlights (shared moments)

  final Map<String, int> _hl = {};
  final Map<String, int> _hlAt = {}; // last change per line, on or off, for last-writer-wins

  bool isHighlighted(String lineId) => _hl.containsKey(lineId);

  /// Line ids kept as moments, oldest kept first.
  List<String> get highlights =>
      (_hl.entries.toList()..sort((a, b) => a.value != b.value ? a.value.compareTo(b.value) : a.key.compareTo(b.key))).map((e) => e.key).toList();

  void highlight(String lineId, bool on) {
    // No change, no stamp: a newer stamp kept only here would make this device refuse a change the others accept.
    if (on == isHighlighted(lineId)) return;
    final at = max(_now().millisecondsSinceEpoch, (_hlAt[lineId] ?? -1) + 1);
    if (_applyHl(lineId, on, at)) {
      send({'o': 'hl', 'id': lineId, 'v': on, 'at': at});
      _changed();
    }
  }

  bool _applyHl(String id, bool on, int at) {
    final cur = _hlAt[id];
    // Two changes in the same millisecond (two devices at once): "on" wins everywhere, whatever order they arrive in.
    if (cur != null && (cur > at || (cur == at && !on))) return false;
    _hlAt[id] = at;
    // The winning "on" also sets the line's place in the list, so every device lists the moments in the same order.
    if (on) {
      if (_hl[id] == at) return false;
      _hl[id] = at;
      return true;
    }
    return _hl.remove(id) != null;
  }

  /// A line was erased (disappearing, deleted for everyone): it can't stay a moment.
  void forget(String lineId) {
    if (_hl.remove(lineId) != null) _changed();
  }

  // ---------------------------------------------------------------- countdown

  Countdown? countdown;
  int _cdAt = -1;

  void setCountdown(String label, DateTime? at) {
    // Strictly later than the last change seen, so two quick changes from one device never tie.
    final t = max(_now().millisecondsSinceEpoch, _cdAt + 1);
    final l = label.trim().isEmpty ? defaultCountdownLabel : label.trim();
    _applyCd(at == null ? null : Countdown(label: l, at: at), t);
    send({'o': 'cd', 'x': l, 'v': at?.millisecondsSinceEpoch ?? 0, 'at': t});
    _changed();
  }

  static const defaultCountdownLabel = 'Next revision';

  bool _applyCd(Countdown? c, int at) {
    if (at < _cdAt) return false;
    // Same millisecond from two devices: the larger value wins on every device, so they never disagree.
    String key(Countdown? x) => x == null ? '' : '${x.at.millisecondsSinceEpoch.toString().padLeft(15, '0')}|${x.label}';
    if (at == _cdAt && countdown != null && key(c).compareTo(key(countdown)) <= 0) return false;
    _cdAt = at;
    countdown = c;
    return true;
  }

  // ---------------------------------------------------------------- letters

  final Map<String, Letter> _letters = {};

  /// Every letter, the soonest to open first; opened ones after, newest first.
  List<Letter> get letters {
    final all = _letters.values.toList();
    all.sort((a, b) {
      final ao = a.text != null && !a.mine, bo = b.text != null && !b.mine;
      if (ao != bo) return ao ? 1 : -1;
      return ao ? b.openAt.compareTo(a.openAt) : a.openAt.compareTo(b.openAt);
    });
    return all;
  }

  Letter? letter(String id) => _letters[id];

  /// Theirs that opened and I haven't read yet.
  int get lettersWaiting => _letters.values.where((l) => !l.mine && l.text != null && !l.read).length;

  static const maxLetterLength = 4096;

  Future<Letter> write({required String title, required String text, required DateTime openAt, List<Att> att = const []}) async {
    final id = _newId();
    final key = _random(32), nonce = _random(12);
    // A capsule seals its media keys with the text; a plain letter stays plain text (older versions read it).
    final payload = att.isEmpty ? text : jsonEncode({'cap': 1, 'x': text, 'a': [for (final a in att) a.toJson()]});
    final sealed = await Prim.seal(key, nonce, utf8.encode(payload), aad: utf8.encode('rankwise-letter-$id'));
    final now = _now();
    final blobs = [for (final a in att) a.blob];
    final l = Letter(id: id, mine: true, title: title.trim(), openAt: openAt, at: now, sealed: sealed, nonce: nonce, key: key, text: text, blobs: blobs)
      ..att = att;
    _letters[id] = l;
    send({'o': 'lt', 'id': id, 'ti': l.title, 'oa': openAt.millisecondsSinceEpoch, 'at': now.millisecondsSinceEpoch,
      'c': base64.encode(sealed), 'n': base64.encode(nonce), if (blobs.isNotEmpty) 'bl': blobs});
    send({'o': 'lko', 'id': id, 'k': base64.encode(key)});
    _changed();
    releaseDue();
    return l;
  }

  /// Sends the key of every letter of mine whose date has passed. Run at unlock and on the sweeper tick, by every
  /// device of mine: the first one awake does it; a second release is harmless.
  int releaseDue() {
    final now = _now();
    var n = 0;
    for (final l in _letters.values) {
      if (!l.mine || l.released || l.key == null || l.openAt.isAfter(now)) continue;
      l.released = true;
      send({'o': 'ltk', 'id': l.id, 'k': base64.encode(l.key!)});
      n++;
    }
    if (n > 0) _changed();
    return n;
  }

  void markRead(String id) {
    final l = _letters[id];
    if (l == null || l.mine || l.read || l.text == null) return;
    l.read = true;
    _changed();
  }

  /// Takes a letter of mine back before it opens (its key never goes out).
  void tearUp(String id) {
    final l = _letters[id];
    if (l == null || !l.mine || l.released) return;
    _letters.remove(id);
    send({'o': 'ltx', 'id': id});
    _changed();
  }

  /// The opened payload of a capsule: its text and media.
  static ({String text, List<Att> att})? capsuleOf(String payload) {
    try {
      final j = jsonDecode(payload);
      if (j is! Map || j['cap'] != 1) return null;
      return (text: j['x'] as String, att: [for (final a in j['a'] as List) Att.fromJson((a as Map).cast<String, dynamic>())]);
    } catch (_) {
      return null;
    }
  }

  /// Called with a capsule's blob ids when it arrives here, so the encrypted bytes are fetched and kept now.
  void Function(List<String> blobs)? onBlobs;

  Future<void> _unseal(Letter l) async {
    final k = l.key;
    if (k == null || l.text != null) return;
    try {
      final payload = utf8.decode(await Prim.open(k, l.nonce, l.sealed, aad: utf8.encode('rankwise-letter-${l.id}')));
      final cap = l.capsule ? capsuleOf(payload) : null;
      l.text = cap?.text ?? payload;
      if (cap != null) l.att = cap.att;
      _changed();
    } catch (_) {
      l.key = null; // a key that doesn't fit is ignored; the right one can still come
    }
  }

  // ---------------------------------------------------------------- receiving

  /// An op from the other person ([own] false) or from one of my other devices ([own] true). Returns whether it
  /// was one of ours.
  bool receive(Map<String, Object?> op, {required bool own}) {
    final kind = op['o'];
    if (!kinds.contains(kind)) return false;
    final id = op['id'] as String?;
    // My letter keys only ever come from my own devices; one arriving from the other side is ignored, so a relay
    // slip can never open a letter early.
    if (ownOnly.contains(kind) && !own) return true;
    switch (kind) {
      case 'pu':
        final at = DateTime.fromMillisecondsSinceEpoch(op['at'] as int);
        _logPulse(at);
        if (own) {
          if (lastPulseOut == null || at.isAfter(lastPulseOut!)) lastPulseOut = at;
        } else {
          pulsesWaiting++;
          lastPulseIn = at;
          arrived.value++;
        }
      case 'hl':
        if (id == null || !_applyHl(id, op['v'] == true, op['at'] as int)) return true;
      case 'cd':
        final v = op['v'] as int;
        if (!_applyCd(v == 0 ? null : Countdown(label: op['x'] as String, at: DateTime.fromMillisecondsSinceEpoch(v)), op['at'] as int)) return true;
      case 'lt':
        if (id == null || _letters.containsKey(id)) return true;
        final blobs = ((op['bl'] as List?) ?? const []).cast<String>();
        _letters[id] = Letter(id: id, mine: own, title: op['ti'] as String, openAt: DateTime.fromMillisecondsSinceEpoch(op['oa'] as int),
            at: DateTime.fromMillisecondsSinceEpoch(op['at'] as int), sealed: base64.decode(op['c'] as String), nonce: base64.decode(op['n'] as String),
            blobs: blobs);
        if (blobs.isNotEmpty) onBlobs?.call(blobs);
        final early = _early.remove(id);
        if (early != null) {
          _letters[id]!.key = early;
          unawaited(_unseal(_letters[id]!));
        }
      case 'lko':
      case 'ltk':
        if (id == null) return true;
        final k = base64.decode(op['k'] as String);
        final l = _letters[id];
        if (l == null) {
          _early[id] = k; // the key overtook the letter (a different batch); keep it until the letter lands
          return true;
        }
        if (kind == 'ltk' && own) l.released = true; // another device of mine released it
        if (l.key != null && l.text != null) break;
        l.key = k;
        unawaited(_unseal(l));
      case 'ltx':
        if (id == null) return true;
        final l = _letters[id];
        if (l != null && (l.mine || l.text == null)) _letters.remove(id);
    }
    _changed();
    return true;
  }

  final Map<String, Uint8List> _early = {};

  // ---------------------------------------------------------------- persistence

  String snapshot() => jsonEncode({
        'pw': pulsesWaiting, 'pi': lastPulseIn?.millisecondsSinceEpoch, 'po': lastPulseOut?.millisecondsSinceEpoch, 'pl': _pulseLog,
        'hl': _hl, 'ha': _hlAt,
        if (countdown != null) 'cd': {'x': countdown!.label, 'v': countdown!.at.millisecondsSinceEpoch}, 'ca': _cdAt,
        'lt': [for (final l in _letters.values) l.toJson()],
      });

  /// The shared part for a newly linked device of mine: highlights, countdown and letters (pulses are moments).
  String history() => snapshot();

  Future<void> restore(String? json) async {
    if (json == null) return;
    final j = jsonDecode(json) as Map<String, dynamic>;
    pulsesWaiting = (j['pw'] as int?) ?? 0;
    lastPulseIn = _t(j['pi']);
    lastPulseOut = _t(j['po']);
    _pulseLog
      ..clear()
      ..addAll(((j['pl'] as List?) ?? const []).cast<int>());
    _hl
      ..clear()
      ..addAll(((j['hl'] as Map?) ?? const {}).cast<String, int>());
    _hlAt
      ..clear()
      ..addAll(((j['ha'] as Map?) ?? const {}).cast<String, int>());
    final cd = j['cd'] as Map?;
    countdown = cd == null ? null : Countdown(label: cd['x'] as String, at: DateTime.fromMillisecondsSinceEpoch(cd['v'] as int));
    _cdAt = (j['ca'] as int?) ?? -1;
    _letters.clear();
    for (final x in ((j['lt'] as List?) ?? const []).cast<Map<String, dynamic>>()) {
      final l = Letter.fromJson(x);
      _letters[l.id] = l;
    }
    for (final l in _letters.values) {
      await _unseal(l);
    }
    notifyListeners();
  }

  /// History from my own other device when this one was linked: adds what this device lacks.
  Future<void> merge(String json) async {
    final j = jsonDecode(json) as Map<String, dynamic>;
    final ha = ((j['ha'] as Map?) ?? const {}).cast<String, int>();
    final hl = ((j['hl'] as Map?) ?? const {}).cast<String, int>();
    for (final e in ha.entries) {
      _applyHl(e.key, hl.containsKey(e.key), e.value);
    }
    final cd = j['cd'] as Map?;
    _applyCd(cd == null ? null : Countdown(label: cd['x'] as String, at: DateTime.fromMillisecondsSinceEpoch(cd['v'] as int)), (j['ca'] as int?) ?? -1);
    for (final x in ((j['lt'] as List?) ?? const []).cast<Map<String, dynamic>>()) {
      final l = Letter.fromJson(x);
      if (_letters.containsKey(l.id)) continue;
      _letters[l.id] = l;
      if (l.capsule) onBlobs?.call(l.blobs);
      await _unseal(l);
    }
    _changed();
  }

  static DateTime? _t(Object? v) => v == null ? null : DateTime.fromMillisecondsSinceEpoch(v as int);

  static final _rnd = Random.secure();
  static Uint8List _random(int n) => Uint8List.fromList([for (var i = 0; i < n; i++) _rnd.nextInt(256)]);

  bool _dead = false;
  void _changed() {
    if (_dead) return;
    notifyListeners();
    unawaited(_save?.call(snapshot()));
  }

  @override
  void dispose() {
    _dead = true;
    arrived.dispose();
    super.dispose();
  }
}

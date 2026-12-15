import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'link_preview.dart';
import 'media.dart' show Att;

/// Delivery state of one of my lines (11.4). Ordered: a line only ever moves forward.
enum LineState { pending, sent, delivered, read, failed }

/// One line in the conversation. Neutral names on purpose (7.1).
class Line {
  Line({required this.id, required this.mine, required this.at, required this.text, this.state = LineState.pending, this.replyTo,
      this.forwarded = false, this.att = const [], this.once = false});
  final String id;
  final bool mine;
  final DateTime at;
  String text;
  LineState state;
  final String? replyTo;
  final bool forwarded;

  /// Photos, a voice note or a file (11.15, 11.16). Several photos in one line form an album.
  List<Att> att;

  /// Media still being prepared on this device: shown at once, sent when [Thread.commit] fills in [att].
  bool staged = false;

  /// View once (11.15): [opened] is set when the receiver has looked; then the receiver's copy is gone.
  final bool once;
  bool opened = false;

  /// A voice note the other person has played (the mic turns blue in my bubble).
  bool played = false;

  /// Starred (11.19): a private bookmark, shared only with my own devices.
  bool starred = false;

  /// A call note in the timeline (11.25): `{'v': video, 'h': how it ended, 'ms': length}`. Kept on this device only;
  /// never sent, never unread, no ticks or menu.
  Map<String, Object?>? call;
  bool get isNote => call != null;

  /// A link preview made by the sender (11.17).
  LinkPreview? preview;

  /// Disappearing (11.22): seconds after it is sent (mine) or read (theirs) that this line is erased; 0 means kept.
  int ttl = 0;

  /// When I first saw their line here: the reader's timer starts then.
  DateTime? seenAt;
  DateTime? editedAt;
  bool gone = false; // deleted for everyone
  String? myReaction, theirReaction;
  DateTime? sentAt, deliveredAt, readAt;

  Map<String, Object?> toJson() => {
        'id': id, 'm': mine, 'at': at.millisecondsSinceEpoch, 'x': text, 's': state.index, 'q': replyTo, 'f': forwarded,
        'e': editedAt?.millisecondsSinceEpoch, 'g': gone, 'r1': myReaction, 'r2': theirReaction,
        'ts': sentAt?.millisecondsSinceEpoch, 'td': deliveredAt?.millisecondsSinceEpoch, 'tr': readAt?.millisecondsSinceEpoch,
        if (att.isNotEmpty) 'a': [for (final a in att) a.toJson()], if (once) 'v1': true, if (opened) 'op': true, if (played) 'pl': true,
        if (starred) 'sr': true, if (call != null) 'cn': call, if (preview != null) 'lp': preview!.toJson(),
        if (ttl > 0) 'tt': ttl, if (seenAt != null) 'sa': seenAt!.millisecondsSinceEpoch,
      };

  static List<Att> attOf(Object? v) => [for (final a in (v as List?) ?? const []) Att.fromJson((a as Map).cast<String, dynamic>())];

  static DateTime? _t(Object? v) => v == null ? null : DateTime.fromMillisecondsSinceEpoch(v as int);

  static Line fromJson(Map<String, dynamic> j) => Line(
        id: j['id'] as String, mine: j['m'] as bool, at: _t(j['at'])!, text: j['x'] as String,
        state: LineState.values[j['s'] as int], replyTo: j['q'] as String?, forwarded: (j['f'] as bool?) ?? false,
        att: attOf(j['a']), once: (j['v1'] as bool?) ?? false)
    ..opened = (j['op'] as bool?) ?? false
    ..played = (j['pl'] as bool?) ?? false
    ..starred = (j['sr'] as bool?) ?? false
    ..call = (j['cn'] as Map?)?.cast<String, Object?>()
    ..preview = LinkPreview.fromJson(j['lp'])
    ..ttl = (j['tt'] as int?) ?? 0
    ..seenAt = _t(j['sa'])
    ..editedAt = _t(j['e'])
    ..gone = (j['g'] as bool?) ?? false
    ..myReaction = j['r1'] as String?
    ..theirReaction = j['r2'] as String?
    ..sentAt = _t(j['ts'])
    ..deliveredAt = _t(j['td'])
    ..readAt = _t(j['tr']);
}

/// The transport under a [Thread]: the encrypted mailbox relay (Messenger) in the app, a loopback in tests.
abstract class Link {
  /// Hands ops to the relay. Completes when the relay acknowledged them; throws when it can't be reached.
  Future<void> push(List<Map<String, Object?>> ops);

  /// Ops arriving from the other side, in order.
  set onOps(void Function(List<Map<String, Object?>> ops) handler);
}

/// Where a thread's state is kept between launches (sealed with the database key in the app).
abstract class ThreadStore {
  Future<String?> load();
  Future<void> save(String json);
}

class MemoryThreadStore implements ThreadStore {
  String? data;
  @override
  Future<String?> load() async => data;
  @override
  Future<void> save(String json) async => data = json;
}

/// Limits from section 11.
class ThreadRules {
  static const editWindow = Duration(minutes: 15);
  static const unsendWindow = Duration(days: 2);
  static const giveUpAfter = Duration(hours: 24);
  static const maxLength = 4096;
  static const counterFrom = 3900;
  static const readBatch = Duration(seconds: 1);
  static const draftDebounce = Duration(milliseconds: 300);
  static const maxPins = 3;

  /// Retry backoff (11.9): 1, 2, 4, 8, 16, 30 s, then every 30 s.
  static Duration backoff(int attempt) => Duration(seconds: attempt < 5 ? 1 << attempt : 30);
}

class _Out {
  _Out(this.op, this.lineId);
  final Map<String, Object?> op;
  final String? lineId;
}

/// The conversation's logic, kept apart from the UI so every rule in section 11 can be tested directly.
class Thread extends ChangeNotifier {
  Thread({required this.link, ThreadStore? store, DateTime Function()? clock, this.deviceId = 'd'})
      : store = store ?? MemoryThreadStore(),
        _now = clock ?? DateTime.now {
    link.onOps = _receive;
  }

  final Link link;
  final ThreadStore store;
  final String deviceId;
  final DateTime Function() _now;

  final List<Line> _lines = [];
  final Map<String, Line> _byId = {};
  final List<_Out> _outbox = [];
  final Set<String> _seenOps = {};
  final Set<String> _hidden = {};

  /// Lines deleted for everyone: erased outright, with no placeholder. Their ids are kept (and nothing else) so a
  /// copy arriving late, or in another device's history, never brings one back.
  final Set<String> _erased = {};
  final Set<String> _readQueue = {};
  int _attempt = 0, _seq = 0;
  bool _flying = false, _kick = false, _dead = false;
  Timer? _retry, _readTimer, _draftTimer;

  /// Settings that are reciprocal (11.21): with read receipts off, none are sent and theirs aren't shown.
  bool readReceipts = true;
  bool online = true;
  String draft = '';

  /// Scheduled lines (11.27), soonest first: synced to my own devices, and sent by whichever of them is awake at
  /// the time. The line keeps the schedule's id, so if two of my devices both send it, it still shows once.
  final List<({String id, String text, DateTime at, String? replyTo})> scheduled = [];

  void schedule(String text, DateTime at, {String? replyTo}) {
    final id = _newId();
    _applySchedule(id, text, at.millisecondsSinceEpoch, replyTo);
    _queue({'o': 'sc', 'id': id, 'x': text, 'at': at.millisecondsSinceEpoch, 'q': replyTo});
    notifyListeners();
    unawaited(save());
  }

  void _applySchedule(String id, String text, int at, String? replyTo) {
    if (scheduled.any((x) => x.id == id) || _byId.containsKey(id)) return;
    scheduled
      ..add((id: id, text: text, at: DateTime.fromMillisecondsSinceEpoch(at), replyTo: replyTo))
      ..sort((a, b) => a.at.compareTo(b.at));
  }

  /// Deletes a scheduled line on every one of my devices.
  void unschedule(String id) {
    final before = scheduled.length;
    scheduled.removeWhere((x) => x.id == id);
    if (scheduled.length == before) return;
    _queue({'o': 'scx', 'id': id});
    notifyListeners();
    unawaited(save());
  }

  /// Sends a scheduled line now.
  void sendScheduledNow(String id) {
    final i = scheduled.indexWhere((x) => x.id == id);
    if (i < 0) return;
    final x = scheduled.removeAt(i);
    send(x.text, replyTo: x.replyTo, id: x.id);
  }

  /// Sends what is due. Run every minute (and at unlock) on each of my devices.
  int sendDue() {
    final now = _now();
    final due = [for (final x in scheduled) if (!x.at.isAfter(now)) x.id];
    for (final id in due) {
      sendScheduledNow(id);
    }
    return due.length;
  }

  /// Disappearing messages default (11.22): off, 24 hours, 7 days or 90 days. Applies to new lines; shared by both.
  Duration disappearAfter = Duration.zero;
  int _disappearAt = 0;
  static const disappearChoices = [Duration.zero, Duration(hours: 24), Duration(days: 7), Duration(days: 90)];

  /// Pinned lines (11.19) with when each was pinned, at most [ThreadRules.maxPins]; shared by both people. Ordered by
  /// pin time (then id), so two people pinning at once end up with the same strip.
  final Map<String, int> _pinAt = {};
  List<String> get pins => (_pinAt.entries.toList()..sort((a, b) => a.value != b.value ? a.value.compareTo(b.value) : a.key.compareTo(b.key)))
      .map((e) => e.key)
      .toList();

  /// Last id of theirs I've marked read; everything after it from them is unread.
  String? readUpTo;

  /// The other side's reactions to my lines that arrived since [takeReactionNotice] (for the jump button dot, 11.7).
  String? reactionNotice;

  List<Line> get lines => [for (final l in _lines) if (!_hidden.contains(l.id)) l];
  Line? byId(String id) => _byId[id];
  int get queued => _outbox.length;

  String _newId() => '$deviceId-${_now().microsecondsSinceEpoch.toRadixString(36)}-${(_seq++).toRadixString(36)}-${Random().nextInt(1 << 30).toRadixString(36)}';

  // ---------------------------------------------------------------- persistence

  Future<void> restore() async {
    final s = await store.load();
    if (s == null) return;
    final j = jsonDecode(s) as Map<String, dynamic>;
    _lines.clear();
    _byId.clear();
    for (final l in (j['l'] as List).cast<Map<String, dynamic>>()) {
      final line = Line.fromJson(l);
      if (line.gone) {
        _erased.add(line.id); // a placeholder kept by an older version goes now
        continue;
      }
      _add(line);
    }
    _outbox
      ..clear()
      ..addAll([for (final o in (j['o'] as List).cast<Map<String, dynamic>>()) _Out((o['op'] as Map).cast<String, Object?>(), o['l'] as String?)]);
    _seenOps.addAll((j['seen'] as List).cast<String>());
    _hidden.addAll((j['h'] as List).cast<String>());
    _erased.addAll(((j['er'] as List?) ?? const []).cast<String>());
    draft = (j['d'] as String?) ?? '';
    readUpTo = j['ru'] as String?;
    readReceipts = (j['rr'] as bool?) ?? true;
    disappearAfter = Duration(seconds: (j['dm'] as int?) ?? 0);
    scheduled.clear();
    for (final x in ((j['sc'] as List?) ?? const []).cast<Map<String, dynamic>>()) {
      _applySchedule(x['id'] as String, x['x'] as String, x['at'] as int, x['q'] as String?);
    }
    _disappearAt = (j['dma'] as int?) ?? 0;
    _pinAt
      ..clear()
      ..addAll(((j['pn'] as Map?) ?? const {}).cast<String, int>());
    notifyListeners();
    _pump();
  }

  String snapshot() => jsonEncode({
        'l': [for (final l in _lines) if (!l.staged) l.toJson()],
        'o': [for (final o in _outbox) {'op': o.op, 'l': o.lineId}],
        'seen': _seenOps.toList(),
        'h': _hidden.toList(),
        'er': _erased.toList(),
        'd': draft,
        'ru': readUpTo,
        'rr': readReceipts,
        'pn': _pinAt,
        'dm': disappearAfter.inSeconds,
        'sc': [for (final x in scheduled) {'id': x.id, 'x': x.text, 'at': x.at.millisecondsSinceEpoch, 'q': x.replyTo}],
        'dma': _disappearAt,
      });

  Future<void> save() => store.save(snapshot());

  /// Drafts are saved on every change, debounced 300 ms (11.8).
  void setDraft(String text) {
    draft = text;
    _draftTimer?.cancel();
    _draftTimer = Timer(ThreadRules.draftDebounce, save);
  }

  // ---------------------------------------------------------------- sending

  void _add(Line l) {
    if (_erased.contains(l.id)) return;
    _byId[l.id] = l;
    // Insert in time order; arrivals out of order still land in the right place.
    var i = _lines.length;
    // Same millisecond from two devices: the sending device's id decides, so every device agrees; lines from one
    // device keep their send order (11.9).
    String dev(Line x) => x.id.split('-').first;
    while (i > 0 && (_lines[i - 1].at.isAfter(l.at) || (_lines[i - 1].at == l.at && dev(_lines[i - 1]).compareTo(dev(l)) > 0))) {
      i--;
    }
    _lines.insert(i, l);
  }

  Map<String, Object?> _tOp(Line l) => {'o': 't', 'id': l.id, 'at': l.at.millisecondsSinceEpoch, 'x': l.text, 'q': l.replyTo, 'f': l.forwarded,
        if (l.att.isNotEmpty) 'a': [for (final a in l.att) a.toJson()], if (l.once) 'v1': true,
        if (l.preview != null) 'lp': l.preview!.toJson(), if (l.ttl > 0) 'tt': l.ttl};

  Line send(String text, {String? replyTo, bool forwarded = false, List<Att> att = const [], bool once = false, LinkPreview? preview, String? id}) {
    final t = text.length > ThreadRules.maxLength ? text.substring(0, ThreadRules.maxLength) : text;
    // Kept to the millisecond, as every other device will see it.
    final now = DateTime.fromMillisecondsSinceEpoch(_now().millisecondsSinceEpoch);
    final l = Line(id: id ?? _newId(), mine: true, at: now, text: t, replyTo: replyTo, forwarded: forwarded, att: att, once: once && att.isNotEmpty)
      ..preview = preview
      ..ttl = disappearAfter.inSeconds;
    _add(l);
    _queue(_tOp(l), l.id);
    draft = '';
    _draftTimer?.cancel();
    notifyListeners();
    unawaited(save());
    return l;
  }

  /// A media line appears at once with its preview (11.15: thumbnail in under 100 ms, the shape reserved so the list
  /// never jumps), and is sent by [commit] once its media is encrypted.
  Line stage(String text, List<Att> previews, {bool once = false}) {
    final now = DateTime.fromMillisecondsSinceEpoch(_now().millisecondsSinceEpoch);
    final l = Line(id: _newId(), mine: true, at: now, text: text, att: previews, once: once)..staged = true;
    _add(l);
    notifyListeners();
    return l;
  }

  void commit(String id, List<Att> att) {
    final l = _byId[id];
    if (l == null || !l.staged) return;
    l
      ..att = att
      ..staged = false;
    _queue(_tOp(l), l.id);
    notifyListeners();
    unawaited(save());
  }

  /// Preparing failed (unreadable file): the staged line goes.
  void dropStaged(String id) {
    final l = _byId[id];
    if (l == null || !l.staged) return;
    _lines.remove(l);
    _byId.remove(id);
    notifyListeners();
  }

  void _queue(Map<String, Object?> op, [String? lineId]) {
    op['u'] = _newId();
    _outbox.add(_Out(op, lineId));
    _pump();
  }

  /// Sends the whole outbox in order as one batch, so line N+1 is never sent before line N (11.9).
  Future<void> _pump() async {
    if (_flying || _outbox.isEmpty || _retry != null) return;
    _flying = true;
    final batch = List.of(_outbox);
    try {
      if (!online) throw StateError('offline');
      await link.push([for (final o in batch) o.op]);
      _outbox.removeRange(0, batch.length);
      _attempt = 0;
      final t = _now();
      for (final o in batch) {
        final l = o.lineId == null ? null : _byId[o.lineId];
        if (l != null && l.state == LineState.pending) {
          l.state = LineState.sent;
          l.sentAt = t;
        }
      }
      notifyListeners();
      unawaited(save());
    } catch (_) {
      // Lines older than 24 h give up; the rest wait for the backoff.
      final t = _now();
      for (final o in batch) {
        final l = o.lineId == null ? null : _byId[o.lineId];
        if (l != null && l.state == LineState.pending && t.difference(l.at) >= ThreadRules.giveUpAfter) {
          l.state = LineState.failed;
          _outbox.remove(o);
        }
      }
      notifyListeners();
      if (_outbox.isEmpty) {
        _attempt = 0;
        return;
      }
      _retry = Timer(ThreadRules.backoff(_attempt++), () {
        _retry = null;
        _pump();
      });
    } finally {
      _flying = false;
    }
    if (_dead) return;
    if (_kick) {
      _kick = false;
      _retry?.cancel();
      _retry = null;
      _attempt = 0;
    }
    if (_outbox.isNotEmpty && _retry == null) unawaited(_pump());
  }

  /// The connection came back: send now instead of waiting out the backoff.
  void reconnected() {
    online = true;
    if (_flying) _kick = true;
    _retry?.cancel();
    _retry = null;
    _attempt = 0;
    _pump();
  }

  /// Retry a failed line (11.4: click the red mark).
  void retry(String id) {
    final l = _byId[id];
    if (l == null || l.state != LineState.failed) return;
    l.state = LineState.pending;
    _queue(_tOp(l), l.id);
    notifyListeners();
  }

  // ---------------------------------------------------------------- edit, delete, react

  /// Called with a view-once line I opened on another device, so this device drops its copy too.
  void Function(Line l)? openedElsewhere;

  /// View once (11.15): the receiver looked. Their copy goes (the caller forgets the bytes); the sender sees "Opened".
  void markOpened(String id) {
    final l = _byId[id];
    if (l == null || l.mine || !l.once || l.opened) return;
    l.opened = true;
    _queue({'o': 'vo', 'id': id});
    notifyListeners();
    unawaited(save());
  }

  /// A voice note of theirs was played here.
  void markPlayed(String id) {
    final l = _byId[id];
    if (l == null || l.mine || l.played) return;
    l.played = true;
    _queue({'o': 'pl', 'id': id});
    notifyListeners();
    unawaited(save());
  }

  // ---------------------------------------------------------------- pins, stars, call notes (11.19, 11.25)

  /// Forward within the conversation (11.26): a new line of mine with the same text and media (the encrypted blobs
  /// are reused, nothing is uploaded again) and a "Forwarded" label.
  Line? forward(String id) {
    final l = _byId[id];
    if (l == null || l.gone || l.isNote || l.staged || l.once) return null;
    return send(l.text, forwarded: true, att: l.att, preview: l.preview);
  }

  /// Changes the disappearing default for both people and notes it in the timeline of each.
  void setDisappearing(Duration d) {
    if (d == disappearAfter) return;
    final at = _now().millisecondsSinceEpoch;
    _applyDisappear(d.inSeconds, at, mine: true);
    _queue({'o': 'dm', 'v': d.inSeconds, 'at': at});
    notifyListeners();
    unawaited(save());
  }

  bool _applyDisappear(int secs, int at, {required bool mine}) {
    if (at < _disappearAt) return false; // an older change that arrived late
    _disappearAt = at;
    if (secs == disappearAfter.inSeconds) return false;
    disappearAfter = Duration(seconds: secs);
    final l = Line(id: _newId(), mine: mine, at: DateTime.fromMillisecondsSinceEpoch(at), text: '', state: LineState.read)
      ..call = {'k': 'dm', 's': secs};
    _add(l);
    return true;
  }

  /// When [l] disappears, or null if it doesn't (yet: theirs start when first seen here).
  DateTime? expiresAt(Line l) {
    if (l.ttl <= 0) return null;
    final from = l.mine ? l.at : l.seenAt;
    return from?.add(Duration(seconds: l.ttl));
  }

  /// Erases expired lines and their media (11.22). Run every minute and at every unlock.
  int sweep() {
    final now = _now();
    final gone = [for (final l in _lines) if (expiresAt(l)?.isBefore(now) ?? false) l];
    for (final l in gone) {
      if (l.att.isNotEmpty) onGone?.call(l);
      _lines.remove(l);
      _byId.remove(l.id);
      _pinAt.remove(l.id);
      if (readUpTo == l.id) readUpTo = _lines.isEmpty ? null : _lines.lastWhere((x) => !x.mine, orElse: () => _lines.last).id;
    }
    if (gone.isNotEmpty) {
      notifyListeners();
      unawaited(save());
    }
    return gone.length;
  }

  bool isPinned(String id) => _pinAt.containsKey(id);

  /// Pins or unpins for both people. A fourth pin pushes out the oldest.
  void pin(String id, bool on) {
    final l = _byId[id];
    if (l == null || l.isNote || (on && l.gone)) return;
    final at = _now().millisecondsSinceEpoch;
    if (_applyPin(id, on, at)) {
      _queue({'o': 'pn', 'id': id, 'v': on, 'at': at});
      notifyListeners();
      unawaited(save());
    }
  }

  bool _applyPin(String id, bool on, int at) {
    if (on == _pinAt.containsKey(id)) return false;
    if (on) {
      _pinAt[id] = at;
      while (_pinAt.length > ThreadRules.maxPins) {
        _pinAt.remove(pins.first);
      }
    } else {
      _pinAt.remove(id);
    }
    return true;
  }

  /// Pinned lines that still exist, newest pin first.
  List<Line> get pinned => [for (final id in pins.reversed) if (_byId[id] case final l? when !l.gone && !_hidden.contains(id)) l];

  void star(String id, bool on) {
    final l = _byId[id];
    if (l == null || l.isNote || l.starred == on) return;
    l.starred = on;
    _queue({'o': 'sr', 'id': id, 'v': on});
    notifyListeners();
    unawaited(save());
  }

  List<Line> get starred => [for (final l in lines) if (l.starred && !l.gone) l];

  /// Adds a call note at [at] (the call's start). Local to this device.
  void addCallNote({required bool video, required bool mine, required String how, Duration? length, DateTime? at}) {
    final when = DateTime.fromMillisecondsSinceEpoch((at ?? _now()).millisecondsSinceEpoch);
    final l = Line(id: _newId(), mine: mine, at: when, text: '', state: LineState.read)
      ..call = {'v': video, 'h': how, if (length != null) 'ms': length.inMilliseconds};
    _add(l);
    notifyListeners();
    unawaited(save());
  }

  bool canEdit(Line l) => !l.isNote && l.mine && !l.gone && _now().difference(l.at) <= ThreadRules.editWindow;
  bool canUnsend(Line l) => !l.isNote && l.mine && !l.gone && !l.staged;

  /// The last line I sent that can still be edited (↑ in an empty composer, 11.14).
  Line? lastEditable() {
    for (final l in lines.reversed) {
      if (l.mine) return canEdit(l) ? l : null;
    }
    return null;
  }

  bool edit(String id, String text) {
    final l = _byId[id];
    if (l == null || !canEdit(l) || text.trim().isEmpty || text == l.text) return false;
    l.text = text;
    l.editedAt = _now();
    _queue({'o': 'e', 'id': id, 'x': text});
    notifyListeners();
    return true;
  }

  /// Delete for me: local only; [unhide] within the 5-second undo window brings it back.
  void hide(String id) {
    _hidden.add(id);
    notifyListeners();
    unawaited(save());
  }

  void unhide(String id) {
    _hidden.remove(id);
    notifyListeners();
    unawaited(save());
  }

  bool unsend(String id) {
    final l = _byId[id];
    if (l == null || !canUnsend(l)) return false;
    _gone(l);
    _queue({'o': 'd', 'id': id});
    notifyListeners();
    unawaited(save());
    return true;
  }

  /// Delete for everyone: the caller drops the line's media from this device and the relay (11.14).
  void Function(Line l)? onGone;

  /// Deleted for everyone: the line is erased on this device with no trace, as are its media, its pin, its star and
  /// its scheduled copy. Quotes of it lose their quote.
  void _gone(Line l) {
    if (l.att.isNotEmpty) onGone?.call(l);
    l
      ..gone = true
      ..text = ''
      ..att = const []
      ..preview = null
      ..myReaction = null
      ..theirReaction = null;
    _erased.add(l.id);
    final i = _lines.indexOf(l);
    _lines.remove(l);
    _byId.remove(l.id);
    _pinAt.remove(l.id);
    _hidden.remove(l.id);
    _readQueue.remove(l.id);
    if (reactionNotice == l.id) reactionNotice = null;
    if (readUpTo == l.id) {
      // The read cursor steps back to the line before it, so nothing reads as unread.
      String? prev;
      for (var k = i - 1; k >= 0; k--) {
        if (!_lines[k].mine) {
          prev = _lines[k].id;
          break;
        }
      }
      readUpTo = prev ?? (i > 0 && i - 1 < _lines.length ? _lines[i - 1].id : null);
    }
  }

  /// Whether [id] was deleted for everyone (its quote shows nothing).
  bool wasErased(String id) => _erased.contains(id);

  /// Ops this thread doesn't know (shared desk, keepsakes): queued with the same order, retry and dedupe as lines.
  void queueOp(Map<String, Object?> op) => _queue(op);

  /// Called for ops this thread doesn't know, from the other person ([own] false) or my other devices.
  void Function(Map<String, Object?> op, {required bool own})? onExtraOp;

  /// One reaction per person; the same emoji again removes it (11.11).
  void react(String id, String emoji) {
    final l = _byId[id];
    if (l == null || l.gone) return;
    l.myReaction = l.myReaction == emoji ? null : emoji;
    _queue({'o': 'r', 'id': id, 'v': l.myReaction ?? ''});
    notifyListeners();
  }

  // ---------------------------------------------------------------- read receipts

  /// Lines of theirs after [readUpTo].
  List<Line> unread() {
    final all = lines;
    var start = 0;
    if (readUpTo != null) {
      final i = all.indexWhere((l) => l.id == readUpTo);
      if (i >= 0) start = i + 1;
    }
    return [for (final l in all.skip(start)) if (!l.mine && !l.gone && !l.isNote) l];
  }

  /// Called by the list when a line of theirs has been visible long enough (11.5). Receipts go out at most once a second.
  void seen(String id) {
    final l = _byId[id];
    if (l == null || l.mine || l.isNote) return;
    if (l.ttl > 0 && l.seenAt == null) {
      l.seenAt = _now();
      unawaited(save());
    }
    final i = _lines.indexOf(l);
    final cur = readUpTo == null ? -1 : _lines.indexWhere((x) => x.id == readUpTo);
    if (i > cur) {
      readUpTo = id;
      notifyListeners(); // the read cursor moves (14.3)
    }
    if (!readReceipts) return;
    _readQueue.add(id);
    _readTimer ??= Timer(ThreadRules.readBatch, () {
      _readTimer = null;
      if (_readQueue.isEmpty) return;
      _queue({'o': 'k', 's': LineState.read.index, 'ids': _readQueue.toList()});
      _readQueue.clear();
    });
  }

  // ---------------------------------------------------------------- receiving

  void _receive(List<Map<String, Object?>> ops) {
    final delivered = <String>[];
    var changed = false;
    for (final op in ops) {
      final u = op['u'] as String?;
      if (u != null && !_seenOps.add(u)) continue; // idempotent by op id
      final id = op['id'] as String?;
      switch (op['o']) {
        case 't':
          if (_byId.containsKey(id)) break;
          _add(Line(id: id!, mine: false, at: DateTime.fromMillisecondsSinceEpoch(op['at'] as int), text: op['x'] as String,
              state: LineState.delivered, replyTo: op['q'] as String?, forwarded: (op['f'] as bool?) ?? false,
              att: Line.attOf(op['a']), once: (op['v1'] as bool?) ?? false)
            ..preview = LinkPreview.fromJson(op['lp'])
            ..ttl = (op['tt'] as int?) ?? 0);
          delivered.add(id);
          changed = true;
        case 'e':
          final l = _byId[id];
          if (l != null && !l.mine && !l.gone) {
            l.text = op['x'] as String;
            l.editedAt = _now();
            changed = true;
          }
        case 'd':
          final l = _byId[id];
          if (l != null && !l.mine) {
            _gone(l);
            changed = true;
          } else if (l == null && id != null && _erased.add(id)) {
            changed = true; // the delete overtook the line: it will never show
          }
        case 'r':
          final l = _byId[id];
          if (l != null && !l.gone) {
            final v = op['v'] as String;
            l.theirReaction = v.isEmpty ? null : v;
            if (l.mine && v.isNotEmpty) reactionNotice = l.id;
            changed = true;
          }
        case 'vo':
          final l = _byId[id];
          if (l != null && l.mine && l.once && !l.opened) {
            l.opened = true;
            changed = true;
          }
        case 'pl':
          final l = _byId[id];
          if (l != null && l.mine && !l.played) {
            l.played = true;
            changed = true;
          }
        case 'pn':
          if (id != null && (_byId[id] != null || op['v'] != true) && _applyPin(id, op['v'] == true, (op['at'] as int?) ?? 0)) changed = true;
        case 'dm':
          if (_applyDisappear(op['v'] as int, op['at'] as int, mine: false)) changed = true;
        case 'k':
          final s = LineState.values[op['s'] as int];
          if (s == LineState.read && !readReceipts) break; // reciprocal
          final t = _now();
          for (final x in (op['ids'] as List).cast<String>()) {
            final l = _byId[x];
            if (l == null || !l.mine || l.state == LineState.failed) continue;
            // Receipts can name a later line; everything of mine up to it is at least that far.
            for (final m in _lines) {
              if (!m.mine || m.state == LineState.failed || m.state.index >= s.index || m.at.isAfter(l.at)) continue;
              if (m.state == LineState.pending) continue; // never ahead of the send order
              m.state = s;
              if (s == LineState.delivered) m.deliveredAt ??= t;
              if (s == LineState.read) {
                m.deliveredAt ??= t;
                m.readAt ??= t;
              }
            }
            changed = true;
          }
        default:
          onExtraOp?.call(op, own: false);
      }
    }
    if (delivered.isNotEmpty) _queue({'o': 'k', 's': LineState.delivered.index, 'ids': delivered});
    if (changed) {
      notifyListeners();
      unawaited(save());
    }
  }

  // ---------------------------------------------------------------- my other devices (10.2)

  /// Ops that one of my own other devices sent: they are mine, so they mirror here as mine.
  void receiveOwn(List<Map<String, Object?>> ops) {
    var changed = false;
    for (final op in ops) {
      final u = op['u'] as String?;
      if (u != null && !_seenOps.add(u)) continue;
      final id = op['id'] as String?;
      switch (op['o']) {
        case 't':
          if (scheduled.any((x) => x.id == id)) scheduled.removeWhere((x) => x.id == id); // sent by my other device
          if (_byId.containsKey(id)) break;
          final at = DateTime.fromMillisecondsSinceEpoch(op['at'] as int);
          _add(Line(id: id!, mine: true, at: at, text: op['x'] as String, state: LineState.sent, replyTo: op['q'] as String?, forwarded: (op['f'] as bool?) ?? false,
              att: Line.attOf(op['a']), once: (op['v1'] as bool?) ?? false)
            ..sentAt = at
            ..preview = LinkPreview.fromJson(op['lp'])
            ..ttl = (op['tt'] as int?) ?? 0);
          changed = true;
        case 'e':
          final l = _byId[id];
          if (l != null && l.mine && !l.gone) {
            l.text = op['x'] as String;
            l.editedAt = _now();
            changed = true;
          }
        case 'd':
          final l = _byId[id];
          if (l != null && l.mine) {
            _gone(l);
            changed = true;
          } else if (l == null && id != null && _erased.add(id)) {
            changed = true;
          }
        case 'r':
          final l = _byId[id];
          if (l != null && !l.gone) {
            final v = op['v'] as String;
            l.myReaction = v.isEmpty ? null : v;
            changed = true;
          }
        case 'vo':
          // I looked at it on another device: it's gone here too.
          final l = _byId[id];
          if (l != null && !l.mine && l.once && !l.opened) {
            l.opened = true;
            openedElsewhere?.call(l);
            changed = true;
          }
        case 'pl':
          final l = _byId[id];
          if (l != null && !l.mine) {
            l.played = true;
            changed = true;
          }
        case 'pn':
          if (id != null && (_byId[id] != null || op['v'] != true) && _applyPin(id, op['v'] == true, (op['at'] as int?) ?? 0)) changed = true;
        case 'dm':
          if (_applyDisappear(op['v'] as int, op['at'] as int, mine: true)) changed = true;
        case 'sc':
          _applySchedule(id!, op['x'] as String, op['at'] as int, op['q'] as String?);
          changed = true;
        case 'scx':
          scheduled.removeWhere((x) => x.id == id);
          changed = true;
        case 'sr':
          final l = _byId[id];
          if (l != null && l.starred != (op['v'] == true)) {
            l.starred = op['v'] == true;
            changed = true;
          }
        case 'k':
          // What I read on another device counts as read here too.
          if (op['s'] != LineState.read.index) break;
          for (final x in (op['ids'] as List).cast<String>()) {
            final l = _byId[x];
            if (l == null || l.mine) continue;
            final cur = readUpTo == null ? -1 : _lines.indexWhere((m) => m.id == readUpTo);
            if (_lines.indexOf(l) > cur) {
              readUpTo = l.id;
              changed = true;
            }
          }
        default:
          onExtraOp?.call(op, own: true);
      }
    }
    if (changed) {
      notifyListeners();
      unawaited(save());
    }
  }

  /// History from one of my own devices when this device is linked (10.2): lines this device lacks are added.
  /// [flip] is for history sent by the other person (a restore they approved, 17A.2): their lines are mine.
  void mergeSnapshot(String json, {bool flip = false}) {
    final j = jsonDecode(json) as Map<String, dynamic>;
    var changed = false;
    for (final id in ((j['er'] as List?) ?? const []).cast<String>()) {
      final had = _byId[id];
      if (had != null) {
        _gone(had);
        changed = true;
      } else {
        _erased.add(id);
      }
    }
    for (final l in (j['l'] as List).cast<Map<String, dynamic>>()) {
      final line = flip ? _flipped(Line.fromJson(l)) : Line.fromJson(l);
      if (line.gone) {
        _erased.add(line.id);
        continue;
      }
      if (_byId.containsKey(line.id) || _erased.contains(line.id) || (flip && line.isNote)) continue;
      _add(line);
      changed = true;
    }
    _seenOps.addAll((j['seen'] as List).cast<String>());
    if (!flip) readUpTo ??= j['ru'] as String?;
    if (flip && readUpTo == null) {
      final theirs = _lines.where((l) => !l.mine);
      if (theirs.isNotEmpty) readUpTo = theirs.last.id; // a restored history starts read
    }
    if (changed) {
      notifyListeners();
      unawaited(save());
    }
  }

  static Line _flipped(Line o) => Line(id: o.id, mine: !o.mine, at: o.at, text: o.text, state: LineState.read,
      replyTo: o.replyTo, forwarded: o.forwarded, att: o.att, once: o.once)
    ..preview = o.preview
    ..opened = o.opened
    ..played = o.played
    ..editedAt = o.editedAt
    ..gone = o.gone
    ..myReaction = o.theirReaction
    ..theirReaction = o.myReaction;

  /// The history part of [snapshot], without this device's outbox, draft or hidden lines.
  String history() => jsonEncode({
        'l': [for (final l in _lines) if (!l.staged) l.toJson()],
        'er': _erased.toList(),
        'seen': _seenOps.toList(),
        'ru': readUpTo,
      });

  String? takeReactionNotice() {
    final r = reactionNotice;
    reactionNotice = null;
    return r;
  }

  // ---------------------------------------------------------------- search

  /// Ids of lines containing [q], newest first (11.18).
  List<String> search(String q) {
    final s = q.trim().toLowerCase();
    if (s.isEmpty) return const [];
    return [for (final l in lines.reversed) if (!l.gone && l.text.toLowerCase().contains(s)) l.id];
  }

  @override
  void notifyListeners() {
    if (!_dead) super.notifyListeners();
  }

  @override
  void dispose() {
    _dead = true;
    _retry?.cancel();
    _readTimer?.cancel();
    _draftTimer?.cancel();
    super.dispose();
  }
}

/// Two threads wired back to back in memory: tests, the design sheet and the screenshot harness use it.
class LoopLink implements Link {
  LoopLink();
  LoopLink? other;
  bool up = true;
  Duration delay = Duration.zero;
  void Function(List<Map<String, Object?>>)? _handler;
  final List<List<Map<String, Object?>>> heldForPeer = [];

  /// Whether the far side is connected; while it isn't, the relay holds its inbox (mailbox semantics, 9.4).
  bool peerUp = true;

  static (LoopLink, LoopLink) pair() {
    final a = LoopLink(), b = LoopLink();
    a.other = b;
    b.other = a;
    return (a, b);
  }

  @override
  set onOps(void Function(List<Map<String, Object?>> ops) handler) => _handler = handler;

  @override
  Future<void> push(List<Map<String, Object?>> ops) async {
    if (!up) throw StateError('offline');
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    final copy = jsonDecode(jsonEncode(ops)) as List;
    final batch = [for (final o in copy) (o as Map).cast<String, Object?>()];
    final o = other!;
    if (o.up && peerUp) {
      scheduleMicrotask(() => o._handler?.call(batch));
    } else {
      heldForPeer.add(batch);
    }
  }

  /// The far side reconnects and drains its mailbox in order.
  void releaseHeld() {
    final o = other!;
    for (final b in heldForPeer) {
      o._handler?.call(b);
    }
    heldForPeer.clear();
  }
}

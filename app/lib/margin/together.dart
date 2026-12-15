import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'thread.dart' show ThreadStore, MemoryThreadStore, ThreadRules;

/// The transport for [Together]: small ops over the encrypted relay, beside the conversation's own ops. In the app it
/// is the OpsLink body key 'rt'; in tests a loopback.
abstract class ExtraLink {
  /// Sends to every linked device (mine and theirs). Throws when the relay can't be reached.
  Future<void> push(List<Map<String, Object?>> ops, {bool ping = false});

  /// Ops arriving, with whether they came from one of my own devices.
  set onOps(void Function(List<Map<String, Object?>> ops, bool own) handler);
}

/// Mood shown as a tiny weather mark on the other person's Today screen (round 2, item 3). The index is all that ever
/// leaves the private area; the Practice screen shows only the weather icon.
enum Mood {
  bright('Bright', 'sunny'),
  calm('Calm', 'partly sunny'),
  tired('Tired', 'cloudy'),
  missing('Missing you', 'light rain'),
  stormy('Stressed', 'stormy'),
  busy('Busy', 'windy'),
  late('Up late', 'clear night');

  const Mood(this.label, this.weather);
  final String label, weather;
}

/// One side of a shared page or answer, last write wins (my own devices can both edit my side).
class Side {
  const Side(this.text, this.at);
  final String text;
  final int at;
  Map<String, Object?> toJson() => {'x': text, 'at': at};
  static Side? fromJson(Object? j) => j is Map ? Side(j['x'] as String, j['at'] as int) : null;
}

class DayPair {
  Side? mine, theirs;
  Map<String, Object?> toJson() => {if (mine != null) 'm': mine!.toJson(), if (theirs != null) 't': theirs!.toJson()};
  static DayPair fromJson(Map<String, dynamic> j) => DayPair()
    ..mine = Side.fromJson(j['m'])
    ..theirs = Side.fromJson(j['t']);
}

/// A live focus pulse from the other side: their rhythm, until it stops or [until] passes.
class Pulse {
  const Pulse(this.bpm, this.until);
  final int bpm;
  final DateTime until;
}

/// What a screenshot attempt notice says, kept local like a call note.
class CaptureNotice {
  const CaptureNotice(this.kind, this.at);
  final String kind; // 'shot' or 'rec'
  final DateTime at;
}

/// The small shared rituals of round 2: mood weather, the goodnight streak, one question a day, a shared daily page,
/// the focus pulse, screenshot notices, and which place letters were opened. Kept apart from [Thread] so each rule is
/// testable on its own, and so history is never touched by any of it.
class Together extends ChangeNotifier {
  Together({required this.link, ThreadStore? store, DateTime Function()? clock, this.deviceId = 'd', this.seed = 'rankwise'})
      : store = store ?? MemoryThreadStore(),
        _now = clock ?? DateTime.now {
    link.onOps = _receive;
  }

  final ExtraLink link;
  final ThreadStore store;
  final String deviceId;

  /// Shared by both people (the pair id), so the daily question is the same on every device.
  final String seed;
  final DateTime Function() _now;
  DateTime get now => _now();

  // ---------------------------------------------------------------- state

  Mood? myMood, theirMood;
  int _myMoodAt = 0, _theirMoodAt = 0;

  /// Night key -> when each side said good night.
  final Map<String, ({int? mine, int? theirs})> _nights = {};

  /// Day key -> answers to that day's question.
  final Map<String, DayPair> answers = {};

  /// Day key -> the shared journal page.
  final Map<String, DayPair> pages = {};

  /// Place letters of mine the other person opened, and theirs I opened here.
  final Set<String> openedLetters = {};

  /// Places this device knows, label -> (lat, lng). Never synced: the coordinates stay on this device.
  final Map<String, (double, double)> places = {};

  final List<CaptureNotice> captures = [];

  Pulse? theirPulse;
  Timer? _pulseEnd;

  /// Told when the other person's mood changes, so the Practice screen can show its weather.
  void Function(Mood? m)? onTheirMood;

  /// Told when the other person tried a screenshot or a recording here.
  void Function(CaptureNotice n)? onCapture;

  // ---------------------------------------------------------------- keys

  static String dayKey(DateTime t) => '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';

  /// A night runs from 6 PM to 6 AM: saying good night at 1 AM still counts for the evening before.
  static String nightKey(DateTime t) => dayKey(t.subtract(const Duration(hours: 6)));

  String get today => dayKey(_now());
  String get tonight => nightKey(_now());

  // ---------------------------------------------------------------- mood

  void setMood(Mood? m) {
    // Strictly later than the last change seen, so two quick changes from one device never tie.
    final at = max(_now().millisecondsSinceEpoch, _myMoodAt + 1);
    myMood = m;
    _myMoodAt = at;
    _queue({'o': 'mw', 'v': m?.index ?? -1, 'at': at});
    _changed();
  }

  void _applyMood(Object? v, int at, {required bool own}) {
    final m = (v is int && v >= 0 && v < Mood.values.length) ? Mood.values[v] : null;
    if (own) {
      if (at < _myMoodAt || (at == _myMoodAt && (m?.index ?? -1) <= (myMood?.index ?? -1))) return; // a tie: same choice everywhere
      myMood = m;
      _myMoodAt = at;
    } else {
      if (at < _theirMoodAt || (at == _theirMoodAt && (m?.index ?? -1) <= (theirMood?.index ?? -1))) return;
      theirMood = m;
      _theirMoodAt = at;
      onTheirMood?.call(m);
    }
  }

  // ---------------------------------------------------------------- goodnight

  bool get saidGoodnight => _nights[tonight]?.mine != null;
  bool get theySaidGoodnight => _nights[tonight]?.theirs != null;
  bool get goodnightDone => saidGoodnight && theySaidGoodnight;

  void sayGoodnight() {
    if (saidGoodnight) return;
    final at = _now().millisecondsSinceEpoch;
    _applyNight(tonight, at, own: true);
    _queue({'o': 'gn', 'n': tonight, 'at': at}, ping: true);
    _changed();
  }

  void _applyNight(String n, int at, {required bool own}) {
    final cur = _nights[n] ?? (mine: null, theirs: null);
    _nights[n] = own ? (mine: cur.mine ?? at, theirs: cur.theirs) : (mine: cur.mine, theirs: cur.theirs ?? at);
  }

  bool _complete(String n) {
    final x = _nights[n];
    return x != null && x.mine != null && x.theirs != null;
  }

  /// Nights in a row that both said good night, counting tonight if it is done and otherwise ending last night.
  int get streak {
    var t = _now().subtract(const Duration(hours: 6));
    if (!_complete(dayKey(t))) t = t.subtract(const Duration(days: 1));
    var n = 0;
    while (_complete(dayKey(t))) {
      n++;
      t = DateTime(t.year, t.month, t.day - 1, 12);
    }
    return n;
  }

  /// Whether both said good night on the night of [key] (for the row of moons).
  bool nightComplete(String key) => _complete(key);

  /// The last [n] nights, oldest first, ending tonight.
  List<String> lastNights(int n) {
    final t = _now().subtract(const Duration(hours: 6));
    return [for (var i = n - 1; i >= 0; i--) dayKey(DateTime(t.year, t.month, t.day - i, 12))];
  }

  int get longestStreak {
    final done = (_nights.keys.where(_complete).toList()..sort());
    var best = 0, run = 0;
    DateTime? prev;
    for (final k in done) {
      final d = DateTime.parse(k);
      run = (prev != null && DateTime(prev.year, prev.month, prev.day + 1) == d) ? run + 1 : 1;
      best = max(best, run);
      prev = d;
    }
    return best;
  }

  // ---------------------------------------------------------------- daily question

  String questionFor(String day) {
    var h = 0;
    for (final c in '$seed|$day'.codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    return dailyQuestions[h % dailyQuestions.length];
  }

  String get todaysQuestion => questionFor(today);
  DayPair get todaysAnswers => answers[today] ?? DayPair();

  /// Their answer shows only once both have written (it is on this device, but never on screen before mine).
  bool revealed(String day) => answers[day]?.mine != null && answers[day]?.theirs != null;

  /// Mine can be changed until both have written; after that the day is closed.
  bool canAnswer(String day) => !revealed(day);

  bool answer(String text) {
    final x = text.trim();
    final d = today;
    if (x.isEmpty || !canAnswer(d)) return false;
    final at = _now().millisecondsSinceEpoch;
    _applySide(answers, d, x, at, own: true);
    _queue({'o': 'dq', 'd': d, 'x': x, 'at': at}, ping: true);
    _changed();
    return true;
  }

  /// Past days with both answers, newest first.
  List<String> get answeredDays => (answers.keys.where(revealed).toList()..sort()).reversed.toList();

  // ---------------------------------------------------------------- journal

  Timer? _pageTimer;
  String? _pendingPage;

  /// Writes my side of today's page; sent after a short pause in typing.
  void writePage(String text, {String? day}) {
    final d = day ?? today;
    final at = _now().millisecondsSinceEpoch;
    _applySide(pages, d, text, at, own: true);
    _pendingPage = d;
    _pageTimer?.cancel();
    _pageTimer = Timer(const Duration(milliseconds: 800), flushPage);
    _changed(save: false);
  }

  void flushPage() {
    _pageTimer?.cancel();
    _pageTimer = null;
    final d = _pendingPage;
    if (d == null) return;
    _pendingPage = null;
    final s = pages[d]?.mine;
    if (s == null) return;
    _queue({'o': 'jr', 'd': d, 'x': s.text, 'at': s.at});
    unawaited(save());
  }

  List<String> get pageDays => (pages.keys.toList()..sort()).reversed.toList();

  void _applySide(Map<String, DayPair> m, String d, String x, int at, {required bool own}) {
    final p = m.putIfAbsent(d, DayPair.new);
    if (own) {
      if ((p.mine?.at ?? -1) <= at) p.mine = Side(x, at);
    } else {
      if ((p.theirs?.at ?? -1) <= at) p.theirs = Side(x, at);
    }
  }

  // ---------------------------------------------------------------- focus pulse

  static const maxPulse = Duration(seconds: 60);

  /// Starts (bpm > 0) or stops (0) sharing my rhythm. Live only: a pulse older than a few seconds is never replayed.
  Future<void> pulse(int bpm) async {
    try {
      await link.push([
        {'o': 'hb', 'b': bpm.clamp(0, 200), 'at': _now().millisecondsSinceEpoch, 'u': _newId()}
      ]);
    } catch (_) {}
  }

  void _applyPulse(int bpm, int at) {
    final sent = DateTime.fromMillisecondsSinceEpoch(at);
    final age = _now().difference(sent);
    _pulseEnd?.cancel();
    if (bpm <= 0 || age > const Duration(seconds: 10)) {
      theirPulse = null;
      return;
    }
    final until = sent.add(maxPulse);
    theirPulse = Pulse(bpm, until);
    _pulseEnd = Timer(until.difference(_now()), () {
      theirPulse = null;
      notifyListeners();
    });
  }

  // ---------------------------------------------------------------- screenshot shield

  /// This device saw a screenshot or recording attempt: the other person's devices are told.
  void captured(String kind) => _queue({'o': 'ss', 'k': kind, 'at': _now().millisecondsSinceEpoch});

  // ---------------------------------------------------------------- place letters

  void setPlace(String label, double lat, double lng) {
    places[label] = (lat, lng);
    _changed();
  }

  void forgetPlace(String label) {
    places.remove(label);
    _changed();
  }

  /// Within [radiusM] metres of the saved place.
  bool near(String label, double lat, double lng, {double radiusM = 200}) {
    final p = places[label];
    if (p == null) return false;
    return distanceM(p.$1, p.$2, lat, lng) <= radiusM;
  }

  static double distanceM(double lat1, double lng1, double lat2, double lng2) {
    const r = 6371000.0;
    double rad(double d) => d * pi / 180;
    final dLat = rad(lat2 - lat1), dLng = rad(lng2 - lng1);
    final a = sin(dLat / 2) * sin(dLat / 2) + cos(rad(lat1)) * cos(rad(lat2)) * sin(dLng / 2) * sin(dLng / 2);
    return 2 * r * asin(min(1, sqrt(a)));
  }

  bool isOpen(String lineId) => openedLetters.contains(lineId);

  /// Their letter was opened here: my other devices open it too, and the sender sees "Opened".
  void openLetter(String lineId) {
    if (!openedLetters.add(lineId)) return;
    _queue({'o': 'plo', 'id': lineId});
    _changed();
  }

  // ---------------------------------------------------------------- transport

  final List<Map<String, Object?>> _outbox = [];
  final Set<String> _seen = {};
  bool _flying = false, _dead = false, _kick = false;
  int _attempt = 0, _seq = 0;
  Timer? _retry;

  String _newId() => '$deviceId-${_now().microsecondsSinceEpoch.toRadixString(36)}-${(_seq++).toRadixString(36)}-${Random().nextInt(1 << 30).toRadixString(36)}';

  void _queue(Map<String, Object?> op, {bool ping = false}) {
    op['u'] = _newId();
    _seen.add(op['u'] as String);
    if (ping) op['p'] = true;
    _outbox.add(op);
    unawaited(save());
    _pump();
  }

  int get queued => _outbox.length;

  Future<void> _pump() async {
    if (_flying || _outbox.isEmpty || _retry != null || _dead) return;
    _flying = true;
    final batch = List.of(_outbox);
    try {
      await link.push(batch, ping: batch.any((o) => o['p'] == true));
      _outbox.removeRange(0, batch.length);
      _attempt = 0;
      unawaited(save());
    } catch (_) {
      _retry = Timer(ThreadRules.backoff(_attempt++), () {
        _retry = null;
        _pump();
      });
    } finally {
      _flying = false;
    }
    if (_kick) {
      // The connection came back while this batch was failing: don't wait out the backoff.
      _kick = false;
      _retry?.cancel();
      _retry = null;
      _attempt = 0;
    }
    if (_outbox.isNotEmpty && _retry == null && !_dead) unawaited(_pump());
  }

  /// The connection came back: send now.
  void reconnected() {
    if (_flying) _kick = true;
    _retry?.cancel();
    _retry = null;
    _attempt = 0;
    _pump();
  }

  void _receive(List<Map<String, Object?>> ops, bool own) {
    var changed = false;
    for (final op in ops) {
      final u = op['u'] as String?;
      if (u != null && !_seen.add(u)) continue;
      switch (op['o']) {
        case 'mw':
          _applyMood(op['v'], op['at'] as int, own: own);
          changed = true;
        case 'gn':
          _applyNight(op['n'] as String, op['at'] as int, own: own);
          changed = true;
        case 'dq':
          _applySide(answers, op['d'] as String, op['x'] as String, op['at'] as int, own: own);
          changed = true;
        case 'jr':
          _applySide(pages, op['d'] as String, op['x'] as String, op['at'] as int, own: own);
          changed = true;
        case 'hb':
          if (own) break; // my own rhythm, from my other device
          _applyPulse(op['b'] as int, op['at'] as int);
          changed = true;
        case 'ss':
          if (own) break;
          final n = CaptureNotice(op['k'] as String, DateTime.fromMillisecondsSinceEpoch(op['at'] as int));
          captures.add(n);
          onCapture?.call(n);
          changed = true;
        case 'plo':
          if (openedLetters.add(op['id'] as String)) changed = true;
      }
    }
    if (changed) _changed();
  }

  // ---------------------------------------------------------------- persistence

  void _changed({bool save = true}) {
    notifyListeners();
    if (save) unawaited(this.save());
  }

  Future<void> save() => store.save(snapshot());

  String snapshot() => jsonEncode({
        'mm': myMood?.index, 'mma': _myMoodAt, 'tm': theirMood?.index, 'tma': _theirMoodAt,
        'gn': {for (final e in _nights.entries) e.key: [e.value.mine, e.value.theirs]},
        'dq': {for (final e in answers.entries) e.key: e.value.toJson()},
        'jr': {for (final e in pages.entries) e.key: e.value.toJson()},
        'po': openedLetters.toList(),
        'pc': {for (final e in places.entries) e.key: [e.value.$1, e.value.$2]},
        'cp': [for (final c in captures) [c.kind, c.at.millisecondsSinceEpoch]],
        'o': _outbox,
        'seen': _seen.length > 2000 ? _seen.toList().sublist(_seen.length - 2000) : _seen.toList(),
      });

  Future<void> restore() async {
    final s = await store.load();
    if (s == null) return;
    final j = jsonDecode(s) as Map<String, dynamic>;
    Mood? m(Object? v) => v is int && v >= 0 && v < Mood.values.length ? Mood.values[v] : null;
    myMood = m(j['mm']);
    _myMoodAt = (j['mma'] as int?) ?? 0;
    theirMood = m(j['tm']);
    _theirMoodAt = (j['tma'] as int?) ?? 0;
    _nights.clear();
    for (final e in ((j['gn'] as Map?) ?? const {}).entries) {
      final v = e.value as List;
      _nights[e.key as String] = (mine: v[0] as int?, theirs: v[1] as int?);
    }
    answers
      ..clear()
      ..addAll({for (final e in ((j['dq'] as Map?) ?? const {}).entries) e.key as String: DayPair.fromJson((e.value as Map).cast())});
    pages
      ..clear()
      ..addAll({for (final e in ((j['jr'] as Map?) ?? const {}).entries) e.key as String: DayPair.fromJson((e.value as Map).cast())});
    openedLetters
      ..clear()
      ..addAll(((j['po'] as List?) ?? const []).cast<String>());
    places.clear();
    for (final e in ((j['pc'] as Map?) ?? const {}).entries) {
      final v = e.value as List;
      places[e.key as String] = ((v[0] as num).toDouble(), (v[1] as num).toDouble());
    }
    captures
      ..clear()
      ..addAll([for (final c in ((j['cp'] as List?) ?? const [])) CaptureNotice((c as List)[0] as String, DateTime.fromMillisecondsSinceEpoch(c[1] as int))]);
    _outbox
      ..clear()
      ..addAll([for (final o in ((j['o'] as List?) ?? const [])) (o as Map).cast<String, Object?>()]);
    _seen.addAll(((j['seen'] as List?) ?? const []).cast<String>());
    notifyListeners();
    _pump();
  }

  @override
  void notifyListeners() {
    if (!_dead) super.notifyListeners();
  }

  @override
  void dispose() {
    flushPage();
    _dead = true;
    _retry?.cancel();
    _pulseEnd?.cancel();
    _pageTimer?.cancel();
    super.dispose();
  }
}

/// Two [Together]s back to back in memory, with my-own-device mirroring: tests and the design sheet use it.
class LoopExtraLink implements ExtraLink {
  LoopExtraLink();

  /// The other person's devices.
  final List<LoopExtraLink> theirs = [];

  /// My other devices.
  final List<LoopExtraLink> mine = [];
  bool up = true;
  void Function(List<Map<String, Object?>>, bool)? _handler;
  int pings = 0;

  static (LoopExtraLink, LoopExtraLink) pair() {
    final a = LoopExtraLink(), b = LoopExtraLink();
    a.theirs.add(b);
    b.theirs.add(a);
    return (a, b);
  }

  @override
  set onOps(void Function(List<Map<String, Object?>> ops, bool own) handler) => _handler = handler;

  @override
  Future<void> push(List<Map<String, Object?>> ops, {bool ping = false}) async {
    if (!up) throw StateError('offline');
    if (ping) pings++;
    final copy = [for (final o in jsonDecode(jsonEncode(ops)) as List) (o as Map).cast<String, Object?>()];
    for (final t in theirs) {
      scheduleMicrotask(() => t._handler?.call(copy, false));
    }
    for (final m in mine) {
      scheduleMicrotask(() => m._handler?.call(copy, true));
    }
  }
}

/// One a day, the same for both. Gentle, never prying; the answers stay between the two of you.
const dailyQuestions = [
  'What made you smile today?',
  'What is one small thing you want me to know about your day?',
  'When did you think of me today?',
  'What is a memory of us you keep going back to?',
  'What would our perfect lazy Sunday look like?',
  'What is something you have never told me?',
  'Which song feels like us right now?',
  'What are you looking forward to this week?',
  'What is one thing I do that makes you feel safe?',
  'If we could be anywhere tonight, where would we be?',
  'What is a habit of mine you quietly love?',
  'What was the hardest part of today?',
  'What is one dream you have for us?',
  'What do you miss most when we are apart?',
  'What was your first impression of me?',
  'What is a small promise you want to make me?',
  'What made you proud of yourself today?',
  'Which moment with me would you live again?',
  'What do you want to hear from me more often?',
  'What is something you are scared of that I can help with?',
  'What is your favourite thing about how we talk?',
  'What would you write on a note left in my bag?',
  'What is a place you want us to see together?',
  'How do you want to be cared for when you are tired?',
  'What are you grateful for today?',
  'What did you learn about yourself this week?',
  'What is one thing you would change about today?',
  'What is the sweetest thing someone said to you lately?',
  'What do you imagine us doing a year from now?',
  'What is a tiny thing that always cheers you up?',
  'What was the best part of today?',
  'What is something you want to try together?',
  'When do you feel closest to me?',
  'What is a word that describes us right now?',
  'What would you cook for me on a rainy day?',
  'What is a song you want to play for me?',
  'What do you wish we had more time for?',
  'What are you worried about tonight?',
  'What do you want to celebrate this month?',
  'What is your favourite photo of us, and why?',
  'What is a silly thing that made you laugh today?',
  'What do you want to tell your future self about us?',
  'What is something you admire about me?',
  'How was your heart today, honestly?',
  'What is one thing you want to do for me soon?',
];

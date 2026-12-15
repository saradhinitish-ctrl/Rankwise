import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui' show Offset;

import 'package:flutter/foundation.dart';

import 'thread.dart';

/// What lives on the shared desk.
enum DeskKind {
  /// One pen stroke on the rough-work board.
  stroke,

  /// One track on the study music list.
  track,

  /// One thing on the targets jar.
  target,
}

/// One item on the shared desk. Items merge last-writer-wins by ([at], [by]), so every device of both people ends up
/// with the same desk whatever order the ops arrive in. Deleted items keep a tombstone (id and stamp only).
class DeskItem {
  DeskItem({required this.id, required this.kind, required this.at, required this.by, required this.mine, this.v = const {}, this.del = false});
  final String id;
  final DeskKind kind;
  final int at;
  final String by;
  final bool mine;
  final Map<String, Object?> v;
  final bool del;

  /// Newer than [o]: later stamp, or the same stamp from the device whose id sorts higher.
  bool beats(DeskItem o) => at != o.at ? at > o.at : by.compareTo(o.by) > 0;

  /// On the wire, [mine] says whether the sender made it.
  Map<String, Object?> toJson() => {'id': id, 'k': kind.index, 'at': at, 'by': by, 'm': mine, if (del) 'x': true else 'v': v};

  static DeskItem? fromJson(Object? o, {required bool flip}) {
    if (o is! Map) return null;
    final k = o['k'], id = o['id'], at = o['at'], by = o['by'];
    if (k is! int || k < 0 || k >= DeskKind.values.length || id is! String || at is! int || by is! String) return null;
    final m = o['m'] == true;
    return DeskItem(
      id: id, kind: DeskKind.values[k], at: at, by: by, mine: flip ? !m : m, del: o['x'] == true,
      v: ((o['v'] as Map?) ?? const {}).cast<String, Object?>(),
    );
  }
}

/// One stroke, decoded: points in 0..1 of the board, a pen colour index and a width.
class Stroke {
  Stroke(this.id, this.points, this.color, this.width, this.mine, this.t0);
  final String id;
  final List<Offset> points;
  final int color;
  final double width;
  final bool mine;
  final int t0;

  /// Points are kept to 1/1000 of the board and packed as base-36 pairs: about 6 characters a point.
  static String pack(List<Offset> pts) => [for (final p in pts) '${_q(p.dx).toRadixString(36)},${_q(p.dy).toRadixString(36)}'].join(';');
  static int _q(double v) => (v.clamp(0.0, 1.0) * 1000).round();
  static List<Offset> unpack(String s) {
    final out = <Offset>[];
    for (final p in s.split(';')) {
      final xy = p.split(',');
      if (xy.length != 2) continue;
      final x = int.tryParse(xy[0], radix: 36), y = int.tryParse(xy[1], radix: 36);
      if (x == null || y == null) continue;
      out.add(Offset(x / 1000, y / 1000));
    }
    return out;
  }

  /// Fewer points for a long stroke: drops points closer than [minStep] to the last kept one, then thins to [max].
  static List<Offset> simplify(List<Offset> pts, {double minStep = 0.004, int max = 240}) {
    if (pts.length < 3) return List.of(pts);
    final kept = <Offset>[pts.first];
    for (final p in pts.skip(1)) {
      if ((p - kept.last).distance >= minStep) kept.add(p);
    }
    if (kept.last != pts.last) kept.add(pts.last);
    if (kept.length <= max) return kept;
    final step = kept.length / max;
    return [for (var i = 0; i < max - 1; i++) kept[(i * step).floor()], kept.last];
  }
}

/// The shared desk: a rough-work board, study music and a targets jar, kept the same on every device of both people.
/// Ops ride the conversation's outbox ([Thread.queueOp]), so they keep its order, retries and dedupe.
class SharedDesk extends ChangeNotifier {
  SharedDesk({required this.deviceId, required this.send, DateTime Function()? clock, this.store}) : _now = clock ?? DateTime.now;

  final String deviceId;
  final void Function(Map<String, Object?> op) send;
  final ThreadStore? store;
  final DateTime Function() _now;

  /// Ops of the shared desk.
  static const ops = {'tb', 'tbx'};

  /// Board limits: older strokes beyond [maxStrokes] fall off on every device alike.
  static const maxStrokes = 400;
  static const maxTitle = 200, maxLink = 600, maxTargets = 300, maxTracks = 300;

  final Map<String, DeskItem> _items = {};
  int _clearAt = 0;
  String _clearBy = '';
  int _seq = 0;
  bool _dead = false;

  String _newId() => '$deviceId-${_now().microsecondsSinceEpoch.toRadixString(36)}-${(_seq++).toRadixString(36)}-${Random().nextInt(1 << 30).toRadixString(36)}';

  int _stamp() {
    // Strictly increasing on this device, so two quick changes to one item never tie.
    final t = _now().millisecondsSinceEpoch;
    _last = t > _last ? t : _last + 1;
    return _last;
  }

  int _last = 0;

  // ---------------------------------------------------------------- reading

  List<DeskItem> _live(DeskKind k) => [for (final i in _items.values) if (i.kind == k && !i.del) i];

  List<Stroke> get strokes {
    final list = [
      for (final i in _live(DeskKind.stroke))
        if (((i.v['t0'] as int?) ?? i.at) > _clearAt)
          Stroke(i.id, Stroke.unpack((i.v['p'] as String?) ?? ''), (i.v['c'] as int?) ?? 0, ((i.v['w'] as num?) ?? 2.5).toDouble(), i.mine,
              (i.v['t0'] as int?) ?? i.at)
    ]..sort((a, b) => a.t0 != b.t0 ? a.t0.compareTo(b.t0) : a.id.compareTo(b.id));
    return list.length > maxStrokes ? list.sublist(list.length - maxStrokes) : list;
  }

  /// Study music, oldest first.
  List<DeskItem> get tracks => _live(DeskKind.track)..sort(_byCreated);

  /// Targets: open ones first (oldest first), then done ones (most recently done first).
  List<DeskItem> get targets {
    final all = _live(DeskKind.target);
    final open = [for (final t in all) if (t.v['d'] != true) t]..sort(_byCreated);
    final done = [for (final t in all) if (t.v['d'] == true) t]..sort((a, b) => ((b.v['da'] as int?) ?? 0).compareTo((a.v['da'] as int?) ?? 0));
    return [...open, ...done];
  }

  static int _byCreated(DeskItem a, DeskItem b) {
    final x = (a.v['t0'] as int?) ?? a.at, y = (b.v['t0'] as int?) ?? b.at;
    return x != y ? x.compareTo(y) : a.id.compareTo(b.id);
  }

  DeskItem? item(String id) => _items[id];

  // ---------------------------------------------------------------- changing

  DeskItem _put(DeskKind k, Map<String, Object?> v, {String? id, bool del = false, bool? mine}) {
    final old = id == null ? null : _items[id];
    final it = DeskItem(id: id ?? _newId(), kind: k, at: _stamp(), by: deviceId, mine: mine ?? old?.mine ?? true, v: v, del: del);
    _items[it.id] = it;
    send({'o': 'tb', 'it': it.toJson()});
    notifyListeners();
    unawaited(save());
    return it;
  }

  /// A finished pen stroke (points in 0..1 of the board).
  Stroke? addStroke(List<Offset> points, {int color = 0, double width = 2.5}) {
    final pts = Stroke.simplify(points);
    if (pts.isEmpty) return null;
    final t0 = _now().millisecondsSinceEpoch;
    final it = _put(DeskKind.stroke, {'p': Stroke.pack(pts), 'c': color, 'w': width, 't0': t0});
    return Stroke(it.id, Stroke.unpack(it.v['p'] as String), color, width, true, t0);
  }

  /// Takes back my last stroke still on the board.
  bool undoStroke() {
    final mine = [for (final s in strokes) if (s.mine) s];
    if (mine.isEmpty) return false;
    remove(mine.last.id);
    return true;
  }

  /// Wipes the board for both people.
  void clearBoard() {
    _clearAt = _now().millisecondsSinceEpoch;
    _clearBy = deviceId;
    // Strokes made before the wipe go for good.
    _items.removeWhere((_, i) => i.kind == DeskKind.stroke && ((i.v['t0'] as int?) ?? i.at) <= _clearAt);
    send({'o': 'tbx', 'at': _clearAt, 'by': deviceId});
    notifyListeners();
    unawaited(save());
  }

  DeskItem? addTrack(String title, {String link = ''}) {
    final t = title.trim(), l = link.trim();
    if ((t.isEmpty && l.isEmpty) || tracks.length >= maxTracks) return null;
    return _put(DeskKind.track, {'t': _cut(t.isEmpty ? l : t, maxTitle), if (l.isNotEmpty) 'l': _cut(l, maxLink), 't0': _now().millisecondsSinceEpoch});
  }

  DeskItem? addTarget(String text) {
    final t = text.trim();
    if (t.isEmpty || targets.length >= maxTargets) return null;
    return _put(DeskKind.target, {'t': _cut(t, maxTitle), 't0': _now().millisecondsSinceEpoch});
  }

  /// Ticks a target off (or back on) for both people.
  void tick(String id, bool done) {
    final it = _items[id];
    if (it == null || it.del || it.kind != DeskKind.target || (it.v['d'] == true) == done) return;
    _put(DeskKind.target, {...it.v, 'd': done, 'da': done ? _now().millisecondsSinceEpoch : null}..removeWhere((_, v) => v == null), id: id);
  }

  void remove(String id) {
    final it = _items[id];
    if (it == null || it.del) return;
    _put(it.kind, const {}, id: id, del: true);
  }

  static String _cut(String s, int n) => s.length > n ? s.substring(0, n) : s;

  // ---------------------------------------------------------------- receiving

  /// An op from the other person ([own] false) or from one of my other devices.
  bool receive(Map<String, Object?> op, {required bool own}) {
    var changed = false;
    switch (op['o']) {
      case 'tb':
        final it = DeskItem.fromJson(op['it'], flip: !own);
        if (it != null) changed = _merge(it);
      case 'tbx':
        final at = op['at'], by = op['by'];
        if (at is int && by is String) changed = _mergeClear(at, by);
      default:
        return false;
    }
    if (changed) {
      notifyListeners();
      unawaited(save());
    }
    return changed;
  }

  bool _merge(DeskItem it) {
    if (it.kind == DeskKind.stroke && !it.del && ((it.v['t0'] as int?) ?? it.at) <= _clearAt) return false; // drawn before a wipe
    final old = _items[it.id];
    if (old != null && !it.beats(old)) return false;
    // Who made it never changes, whoever edits it later.
    _items[it.id] = old == null ? it : DeskItem(id: it.id, kind: it.kind, at: it.at, by: it.by, mine: old.mine, v: it.v, del: it.del);
    return true;
  }

  bool _mergeClear(int at, String by) {
    if (at < _clearAt || (at == _clearAt && by.compareTo(_clearBy) <= 0)) return false;
    _clearAt = at;
    _clearBy = by;
    _items.removeWhere((_, i) => i.kind == DeskKind.stroke && ((i.v['t0'] as int?) ?? i.at) <= _clearAt);
    return true;
  }

  // ---------------------------------------------------------------- persistence and new devices

  /// The whole desk, as sent to a newly linked device. [budget] caps its size: the oldest strokes are left out first.
  String snapshot({int budget = 600000}) {
    final rest = [for (final i in _items.values) if (i.kind != DeskKind.stroke) i.toJson()];
    final ink = [for (final i in _items.values) if (i.kind == DeskKind.stroke) i]..sort((a, b) => b.at.compareTo(a.at));
    var size = jsonEncode(rest).length;
    final kept = <Map<String, Object?>>[];
    for (final s in ink) {
      final j = s.toJson();
      size += jsonEncode(j).length + 1;
      if (size > budget) break;
      kept.add(j);
    }
    return jsonEncode({'i': [...rest, ...kept], 'ca': _clearAt, 'cb': _clearBy});
  }

  /// Merges a desk snapshot: this device's own saved one, one from my other device, or the other person's ([flip]).
  void mergeSnapshot(String json, {bool flip = false}) {
    final Map<String, dynamic> j;
    try {
      j = jsonDecode(json) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    var changed = _mergeClear((j['ca'] as int?) ?? 0, (j['cb'] as String?) ?? '');
    for (final o in (j['i'] as List?) ?? const []) {
      final it = DeskItem.fromJson(o, flip: flip);
      if (it != null && _merge(it)) changed = true;
    }
    if (changed) notifyListeners();
  }

  Future<void> restore() async {
    final s = await store?.load();
    if (s != null) mergeSnapshot(s);
  }

  Future<void> save() async => store?.save(snapshot(budget: 1 << 30));

  @override
  void notifyListeners() {
    if (!_dead) super.notifyListeners();
  }

  @override
  void dispose() {
    _dead = true;
    super.dispose();
  }
}

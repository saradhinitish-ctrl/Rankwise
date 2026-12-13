import 'dart:convert';

import 'package:flutter/foundation.dart';

/// Health (spec 24): what each device records about itself, as codes and numbers only.
///
/// The event API takes an [HCode] and a few named numbers, nothing else: there is no field that could carry
/// text someone typed, a name or a file path. Crashes keep the exception's type and the stack frames' source
/// locations, never the exception's message.

enum Level { none, green, amber, red }

/// The rows of the grid (24.2), in the spec's order.
enum Part {
  firebase('Firebase connection'),
  delivery('Delivery'),
  decryption('Decryption'),
  order('Order and gaps'),
  direct('Direct mode'),
  media('Media'),
  notices('Notifications'),
  presence('Presence and typing'),
  calls('Calls'),
  history('History completeness'),
  updates('Updates'),
  usage('Firebase usage'),
  database('Local database'),
  performance('Performance'),
  crashes('Crashes');

  const Part(this.label);
  final String label;
}

/// One stable error code from the catalogue (`HEALTH.md`, 24.6).
class HCode {
  const HCode._(this.id, this.part, this.level, this.short, this.explain, this.todo);
  final String id;
  final Part part;
  final Level level;

  /// Short phrase for the verdict line ("pings delayed").
  final String short;

  /// Plain-English explanation and what you can do yourself (empty when only an update can fix it).
  final String explain, todo;

  static const net001 = HCode._('NET-001', Part.firebase, Level.red, 'cannot reach Firebase',
      'This device cannot reach Firebase although it has a network.', 'Check the Wi-Fi or mobile data; if other apps work, export a report.');
  static const dlv002 = HCode._('DLV-002', Part.delivery, Level.red, 'mailbox not emptying',
      'New lines wait in this device\'s mailbox longer than they should.', 'Keep the app open for a minute on a good network.');
  static const dec003 = HCode._('DEC-003', Part.decryption, Level.red, 'cannot open some lines',
      'A bundle arrived that this device has no key for.', 'Export a report; a removed device may still be sending.');
  static const seq004 = HCode._('SEQ-004', Part.order, Level.red, 'lines out of order',
      'A gap in the order of lines did not fill in.', '');
  static const p2p005 = HCode._('P2P-005', Part.direct, Level.red, 'direct mode failing',
      'The two devices could not connect directly and fell back to the relay.', 'Try both devices on the same Wi-Fi.');
  static const med006 = HCode._('MED-006', Part.media, Level.amber, 'a photo or file is incomplete',
      'Part of a transfer is missing and is being fetched again.', '');
  static const ntf007 = HCode._('NTF-007', Part.notices, Level.red, 'notifications off',
      'Notifications for Rankwise are turned off on this device.', 'Turn on notifications for Rankwise in system settings.');
  static const ntf008 = HCode._('NTF-008', Part.notices, Level.red, 'background service stopped',
      'Android stopped the background service, so pings can be late.', 'Allow Rankwise to run in the background (battery settings).');
  static const prs009 = HCode._('PRS-009', Part.presence, Level.amber, 'presence not updating',
      '"Active" and typing have not updated for over 2 minutes.', '');
  static const cal010 = HCode._('CAL-010', Part.calls, Level.red, 'calls not connecting',
      'A call could not find a network path.', 'Try both devices on the same Wi-Fi.');
  static const his011 = HCode._('HIS-011', Part.history, Level.amber, 'history catching up',
      'This device is still missing part of the history from a linked device.', 'Open the app on the other device for a minute.');
  static const upd012 = HCode._('UPD-012', Part.updates, Level.red, 'update rejected',
      'An update was downloaded but its signature did not check out, so it was not installed.', '');
  static const upd013 = HCode._('UPD-013', Part.updates, Level.red, 'update failed',
      'An update could not be installed.', 'Download the latest version from the website.');
  static const fbq014 = HCode._('FBQ-014', Part.usage, Level.amber, 'Firebase usage high',
      'This month\'s Firebase use is above 80% of the free plan; saver mode is on.', '');
  static const db015 = HCode._('DB-015', Part.database, Level.red, 'local store damaged',
      'A local file failed its integrity check.', '');
  static const prf016 = HCode._('PRF-016', Part.performance, Level.amber, 'stutters',
      'Frames missed their time budget in the last hour.', '');
  static const prf017 = HCode._('PRF-017', Part.performance, Level.amber, 'slow to open',
      'Opening took longer than 2 seconds.', '');
  static const crs018 = HCode._('CRS-018', Part.crashes, Level.amber, 'crashed',
      'The app hit an error it did not handle.', 'Export a report.');
  static const wip019 = HCode._('WIP-019', Part.database, Level.red, 'erase incomplete',
      'An erase was ordered but did not finish on this device.', 'Open the app on a network; it finishes by itself.');

  static const all = [net001, dlv002, dec003, seq004, p2p005, med006, ntf007, ntf008, prs009, cal010, his011, upd012, upd013, fbq014, db015, prf016, prf017, crs018, wip019];
  static HCode? byId(String id) => all.where((c) => c.id == id).firstOrNull;
}

/// Context numbers an event may carry. Anything else is dropped.
const contextKeys = {'lagMs', 'ms', 'count', 'bytes', 'pct', 'retries', 'gap', 'attempts', 'p'};

class HEvent {
  HEvent(this.code, this.at, {this.count = 1, this.ctx = const {}});
  final String code;
  final DateTime at;
  int count;
  final Map<String, num> ctx;

  Map<String, Object?> toJson() => {'code': code, 'at': at.toUtc().toIso8601String(), 'count': count, if (ctx.isNotEmpty) 'context': ctx};
  static HEvent fromJson(Map<String, dynamic> j) => HEvent(j['code'] as String, DateTime.parse(j['at'] as String),
      count: (j['count'] as num).toInt(), ctx: {for (final e in ((j['context'] as Map?) ?? {}).entries) e.key as String: e.value as num});
}

class PartState {
  PartState(this.level, this.since, {this.lastCode, this.count24h = 0});
  final Level level;
  final DateTime since;
  final String? lastCode;
  final int count24h;

  List<Object?> toWire() => [level.index, since.millisecondsSinceEpoch, lastCode, count24h];
  static PartState fromWire(List<dynamic> w) =>
      PartState(Level.values[w[0] as int], DateTime.fromMillisecondsSinceEpoch(w[1] as int), lastCode: w[2] as String?, count24h: w[3] as int);
}

class Frame {
  Frame(this.file, this.line);
  final String file;
  final int line;
  Map<String, Object?> toJson() => {'image': file, 'offset': line};
}

class CrashRecord {
  CrashRecord(this.type, this.at, this.frames, this.appVersion);
  final String type;
  final DateTime at;
  final List<Frame> frames;
  final String appVersion;

  Map<String, Object?> toJson() =>
      {'type': type, 'at': at.toUtc().toIso8601String(), 'appVersion': appVersion, 'frames': [for (final f in frames) f.toJson()]};
  static CrashRecord fromJson(Map<String, dynamic> j) => CrashRecord(j['type'] as String, DateTime.parse(j['at'] as String),
      [for (final f in j['frames'] as List) Frame((f as Map)['image'] as String, (f['offset'] as num).toInt())], j['appVersion'] as String);

  /// Keeps only frames from code (`package:` and `dart:` URIs with a line), never the exception's text.
  static List<Frame> framesOf(StackTrace st) {
    final out = <Frame>[];
    final re = RegExp(r'((?:package|dart):[\w/.\-]+):(\d+)');
    for (final l in st.toString().split('\n')) {
      final m = re.firstMatch(l);
      if (m != null) out.add(Frame(m.group(1)!, int.parse(m.group(2)!)));
      if (out.length == 30) break;
    }
    return out;
  }
}

/// One device's health as the grid shows it: its own, or a summary another device sent (24.4).
class DeviceHealth {
  DeviceHealth({required this.deviceId, required this.platform, required this.version, required this.at, required this.parts, this.crashes7d = 0});
  final String deviceId, platform, version;
  final DateTime at;
  final Map<Part, PartState> parts;
  final int crashes7d;

  Level get worst => parts.values.fold(Level.none, (a, b) => b.level.index > a.index ? b.level : a);

  /// About 1 KB on the wire: levels, times and codes only.
  Map<String, Object?> toWire() => {
        'd': deviceId,
        'p': platform,
        'v': version,
        'a': at.millisecondsSinceEpoch,
        'c': crashes7d,
        's': {for (final e in parts.entries) e.key.name: e.value.toWire()},
      };

  static DeviceHealth? fromWire(Object? o) {
    try {
      final j = (o as Map).cast<String, dynamic>();
      return DeviceHealth(
        deviceId: j['d'] as String,
        platform: j['p'] as String,
        version: j['v'] as String,
        at: DateTime.fromMillisecondsSinceEpoch(j['a'] as int),
        crashes7d: (j['c'] as num?)?.toInt() ?? 0,
        parts: {
          for (final e in (j['s'] as Map).entries)
            if (Part.values.any((p) => p.name == e.key)) Part.values.byName(e.key as String): PartState.fromWire(e.value as List),
        },
      );
    } catch (_) {
      return null;
    }
  }
}

/// This device's recorder. Rolling 14 days, at most 5 MB once serialised (24.3).
class Health extends ChangeNotifier {
  Health({required this.deviceId, required this.platform, required this.version, this.os = '', this.model = '', DateTime Function()? clock})
      : _now = clock ?? DateTime.now;

  String deviceId;
  final String platform, version, os, model;
  final DateTime Function() _now;

  static const keepFor = Duration(days: 14);
  static const maxBytes = 5 * 1024 * 1024;

  final List<HEvent> events = [];
  final List<CrashRecord> crashes = [];
  final Map<Part, PartState> _parts = {};
  final List<int> openMs = [];
  int hitchesTotal = 0;
  final List<DateTime> _hitches = [];
  int firebaseBytes = 0;
  bool saverMode = false;

  /// Summaries received from the other devices, by device id.
  final Map<String, DeviceHealth> peers = {};

  /// Something went wrong. [level] overrides the code's usual colour (for example amber while still retrying).
  void report(HCode code, {Level? level, Map<String, num> ctx = const {}}) {
    final now = _now();
    final clean = {for (final e in ctx.entries) if (contextKeys.contains(e.key)) e.key: e.value};
    final last = events.isEmpty ? null : events.last;
    if (last != null && last.code == code.id && now.difference(last.at) < const Duration(minutes: 1) && mapEquals(last.ctx, clean)) {
      last.count++;
    } else {
      events.add(HEvent(code.id, now, ctx: clean));
    }
    final lv = code.part == Part.crashes ? _crashLevel() : (level ?? code.level);
    final prev = _parts[code.part];
    _parts[code.part] = PartState(lv, prev != null && prev.level == lv ? prev.since : now, lastCode: code.id);
    _trim();
    notifyListeners();
  }

  /// The part works again (green). Its last code is kept for the detail view.
  void ok(Part p) {
    final prev = _parts[p];
    if (prev?.level == Level.green) return;
    if (p == Part.crashes) return; // crashes age out by themselves
    _parts[p] = PartState(Level.green, _now(), lastCode: prev?.lastCode);
    notifyListeners();
  }

  void crash(Object error, StackTrace st) {
    crashes.add(CrashRecord(error.runtimeType.toString(), _now(), CrashRecord.framesOf(st), version));
    if (crashes.length > 20) crashes.removeAt(0);
    report(HCode.crs018);
  }

  void opened(Duration took) {
    openMs.add(took.inMilliseconds);
    if (openMs.length > 200) openMs.removeAt(0);
    if (took > const Duration(seconds: 2)) {
      report(HCode.prf017, ctx: {'ms': took.inMilliseconds});
    }
  }

  /// A frame missed its budget. Five or more in an hour is amber (PRF-016); repeated hours are red.
  void hitch(Duration frame) {
    final now = _now();
    hitchesTotal++;
    _hitches.add(now);
    _hitches.removeWhere((t) => now.difference(t) > const Duration(hours: 1));
    if (_hitches.length >= 5) {
      final repeated = events.where((e) => e.code == HCode.prf016.id && now.difference(e.at) > const Duration(hours: 1) && now.difference(e.at) < const Duration(hours: 3)).isNotEmpty;
      report(HCode.prf016, level: repeated ? Level.red : Level.amber, ctx: {'count': _hitches.length, 'ms': frame.inMilliseconds});
      _hitches.clear();
    }
  }

  int get crashes7d => crashes.where((c) => _now().difference(c.at) < const Duration(days: 7)).length;
  Level _crashLevel() => switch (crashes7d) { 0 => Level.green, 1 => Level.amber, _ => Level.red };

  int count24h(Part p) {
    final now = _now();
    return events.where((e) => HCode.byId(e.code)?.part == p && now.difference(e.at) < const Duration(hours: 24)).fold(0, (a, e) => a + e.count);
  }

  Map<Part, PartState> get parts {
    final out = <Part, PartState>{};
    for (final p in Part.values) {
      var s = _parts[p];
      if (p == Part.crashes && s != null) s = PartState(_crashLevel(), s.since, lastCode: s.lastCode);
      if (s != null) out[p] = PartState(s.level, s.since, lastCode: s.lastCode, count24h: count24h(p));
    }
    return out;
  }

  DeviceHealth snapshot() => DeviceHealth(deviceId: deviceId, platform: platform, version: version, at: _now(), parts: parts, crashes7d: crashes7d);

  void receive(DeviceHealth d) {
    if (d.deviceId == deviceId) return;
    peers[d.deviceId] = d;
    notifyListeners();
  }

  /// After an erase nothing about the private area is kept, not even counts.
  void reset() {
    events.clear();
    crashes.clear();
    _parts.clear();
    openMs.clear();
    peers.clear();
    hitchesTotal = 0;
    _hitches.clear();
    notifyListeners();
  }

  void _trim() {
    final now = _now();
    events.removeWhere((e) => now.difference(e.at) > keepFor);
    while (events.length > 1 && utf8.encode(jsonEncode(toJson())).length > maxBytes) {
      events.removeRange(0, (events.length / 10).ceil());
    }
  }

  // ---------------------------------------------------------------- storage (sealed in the private folder)

  Map<String, Object?> toJson() => {
        'events': [for (final e in events) e.toJson()],
        'crashes': [for (final c in crashes) c.toJson()],
        'parts': {for (final e in _parts.entries) e.key.name: e.value.toWire()},
        'open': openMs,
        'hitches': hitchesTotal,
        'peers': {for (final e in peers.entries) e.key: e.value.toWire()},
      };

  void load(String json) {
    try {
      final j = jsonDecode(json) as Map<String, dynamic>;
      final had = [...events];
      events
        ..clear()
        ..addAll([for (final e in j['events'] as List) HEvent.fromJson(e as Map<String, dynamic>)])
        ..addAll(had);
      final hadCrashes = [...crashes];
      crashes
        ..clear()
        ..addAll([for (final c in j['crashes'] as List) CrashRecord.fromJson(c as Map<String, dynamic>)])
        ..addAll(hadCrashes);
      for (final e in (j['parts'] as Map).entries) {
        _parts.putIfAbsent(Part.values.byName(e.key as String), () => PartState.fromWire(e.value as List));
      }
      openMs.insertAll(0, [for (final x in j['open'] as List) (x as num).toInt()]);
      hitchesTotal += (j['hitches'] as num).toInt();
      for (final e in ((j['peers'] as Map?) ?? {}).entries) {
        final d = DeviceHealth.fromWire(e.value);
        if (d != null) peers.putIfAbsent(e.key as String, () => d);
      }
      _trim();
      notifyListeners();
    } catch (_) {
      report(HCode.db015);
    }
  }
}

/// Debug builds only (24.8): makes each code happen on demand, from code or from `--dart-define=RW_FAULTS=NET-001,DLV-002`.
class Faults {
  static bool enabled = kDebugMode;

  static void inject(Health h, String id, {Level? level}) {
    if (!enabled) return;
    final c = HCode.byId(id);
    if (c == null) return;
    if (c == HCode.crs018) {
      h.crash(StateError('fault injection'), StackTrace.current);
    } else {
      h.report(c, level: level, ctx: const {'p': 1});
    }
  }

  static void fromDefines(Health h) {
    const s = String.fromEnvironment('RW_FAULTS');
    if (s.isEmpty) return;
    for (final id in s.split(',')) {
      inject(h, id.trim());
    }
  }
}

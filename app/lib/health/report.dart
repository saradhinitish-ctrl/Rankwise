import 'dart:convert';

import 'health.dart';

/// The export for Claude Code (24.5): `health-<date>.json` (schema `rankwise.health/1`) and `health-<date>.md`.

const schemaId = 'rankwise.health/1';
const buildNumber = String.fromEnvironment('RW_BUILD', defaultValue: '1');
const buildUuid = String.fromEnvironment('RW_BUILD_UUID', defaultValue: 'dev');

/// "Where to look" for each code: the same files `HEALTH.md` lists.
const whereToLook = {
  'NET-001': 'app/lib/sync/rtdb.dart (stream, _send), app/lib/sync/auth.dart (refresh)',
  'DLV-002': 'app/lib/sync/messenger.dart (_drain, _kickDelete)',
  'DEC-003': 'app/lib/sync/messenger.dart (_drain), app/lib/crypto/session.dart (RecvChain.keyFor)',
  'SEQ-004': 'app/lib/margin/thread.dart (receive, ordering)',
  'P2P-005': 'not built yet (direct mode)',
  'MED-006': 'app/lib/crypto/media.dart',
  'NTF-007': 'app/lib/practice/os_notices.dart (permission), app/lib/main.dart (Background)',
  'NTF-008': 'app/lib/practice/os_notices.dart (keepAlive), android/app/src/main/AndroidManifest.xml',
  'PRS-009': 'app/lib/sync/signals.dart',
  'CAL-010': 'app/lib/margin/call.dart (CallSession), app/lib/margin/call_rtc.dart (ICE servers, connection state)',
  'HIS-011': 'app/lib/sync/ops_link.dart (sendHistory), app/lib/margin/desk_session.dart (_refresh)',
  'UPD-012': 'not built yet (updates)',
  'UPD-013': 'not built yet (updates)',
  'FBQ-014': 'app/lib/sync/rtdb.dart (byte counter)',
  'DB-015': 'app/lib/margin/desk_session.dart (SealedFile), app/lib/health/health.dart (load)',
  'PRF-016': 'app/lib/main.dart (frame timings), the screen open at the time',
  'PRF-017': 'app/lib/ui/margin/margin_area.dart (open), app/lib/margin/desk_session.dart (open)',
  'CRS-018': 'the top frames of the crash',
  'WIP-019': 'app/lib/vault/wipe.dart (checkTombstoneAndWipe, run), app/lib/sync/pair_wipe.dart',
};

/// A device and the label it goes by on this page ("your Mac", "their phone"). Never the name someone typed.
typedef Labelled = ({String label, DeviceHealth d});

List<Labelled> label(List<({DeviceHealth d, bool mine})> ds) {
  final out = <Labelled>[];
  final seen = <String, int>{};
  for (final x in ds) {
    final base = '${x.mine ? 'your' : 'their'} ${x.d.platform == 'android' ? 'phone' : 'Mac'}';
    final n = seen[base] = (seen[base] ?? 0) + 1;
    out.add((label: n == 1 ? base : '$base $n', d: x.d));
  }
  // A second device of a kind gets "1" too, so both read clearly.
  return [
    for (final x in out)
      if (seen[x.label] != null && seen[x.label]! > 1) (label: '${x.label} 1', d: x.d) else x
  ];
}

Level overall(List<Labelled> ds) => ds.fold(Level.none, (a, x) => x.d.worst.index > a.index ? x.d.worst : a);

String _clock(DateTime t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  return '$h:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'am' : 'pm'}';
}

String _upper(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// The one-line verdict: "All good on 4 devices" or "Their phone: pings delayed since 9:12 pm".
String verdict(List<Labelled> ds) {
  final problems = _problems(ds);
  if (problems.isEmpty) return 'All good on ${ds.length} device${ds.length == 1 ? '' : 's'}';
  final w = problems.first;
  final c = HCode.byId(w.s.lastCode ?? '');
  final more = problems.length > 1 ? ' (+${problems.length - 1} more)' : '';
  return '${_upper(w.label)}: ${c?.short ?? w.part.label.toLowerCase()} since ${_clock(w.s.since)}$more';
}

List<({String label, Part part, PartState s})> _problems(List<Labelled> ds) {
  final out = [
    for (final x in ds)
      for (final e in x.d.parts.entries)
        if (e.value.level == Level.amber || e.value.level == Level.red) (label: x.label, part: e.key, s: e.value)
  ];
  out.sort((a, b) => b.s.level.index != a.s.level.index ? b.s.level.index - a.s.level.index : a.s.since.compareTo(b.s.since));
  return out;
}

int _pct(List<int> xs, double q) {
  if (xs.isEmpty) return 0;
  final s = [...xs]..sort();
  return s[((s.length - 1) * q).round()];
}

Map<String, Object?> reportJson({required Health me, required List<Labelled> devices, required String pairHash, required DateTime now}) {
  Map<String, Object?> dev(Labelled x) {
    final own = x.d.deviceId == me.deviceId;
    return {
      'label': x.label,
      'deviceId': x.d.deviceId,
      'platform': x.d.platform,
      'model': own ? me.model : '',
      'os': own ? me.os : '',
      'appVersion': x.d.version,
      'build': own ? buildNumber : '',
      'buildUUID': own ? buildUuid : '',
      'reportedAt': x.d.at.toUtc().toIso8601String(),
      'subsystems': {
        for (final p in Part.values)
          p.name: {
            'status': (x.d.parts[p]?.level ?? Level.none).name,
            if (x.d.parts[p] != null) 'since': x.d.parts[p]!.since.toUtc().toIso8601String(),
            if (x.d.parts[p]?.lastCode != null) 'lastCode': x.d.parts[p]!.lastCode,
            'count24h': x.d.parts[p]?.count24h ?? 0,
          }
      },
      'events': own ? [for (final e in me.events) e.toJson()] : const [],
      'crashes': own ? [for (final c in me.crashes) c.toJson()] : const [],
      'performance': own
          ? {'openMsP50': _pct(me.openMs, 0.5), 'openMsP95': _pct(me.openMs, 0.95), 'hitches': me.hitchesTotal}
          : {'openMsP50': 0, 'openMsP95': 0, 'hitches': 0},
    };
  }

  return {
    'schema': schemaId,
    'generatedAt': now.toUtc().toIso8601String(),
    'pair': pairHash,
    'overall': overall(devices).name,
    'verdict': verdict(devices),
    'devices': [for (final x in devices) dev(x)],
    'firebase': {'bytesThisMonth': me.firebaseBytes, 'saverMode': me.saverMode},
    'dependencies': {'firebase': 'REST API (no SDK)', 'webrtc': 'not used yet', 'sparkle': 'not used yet', 'flutter': '3.50.3'},
  };
}

/// The same data, readable, worst problems first, each with its code and where to look.
String reportMd(Map<String, Object?> j) {
  final b = StringBuffer()
    ..writeln('# Rankwise health report')
    ..writeln()
    ..writeln('- Generated: ${j['generatedAt']}')
    ..writeln('- Schema: ${j['schema']}')
    ..writeln('- Overall: **${(j['overall'] as String).toUpperCase()}**: ${j['verdict']}')
    ..writeln();
  final rows = <({int rank, String line})>[];
  for (final d in (j['devices'] as List).cast<Map<String, Object?>>()) {
    for (final e in (d['subsystems'] as Map).entries) {
      final s = (e.value as Map).cast<String, Object?>();
      final st = s['status'] as String;
      if (st != 'amber' && st != 'red') continue;
      final code = s['lastCode'] as String?;
      final c = code == null ? null : HCode.byId(code);
      rows.add((
        rank: st == 'red' ? 0 : 1,
        line: '- **${st.toUpperCase()}** · ${d['label']} · ${Part.values.byName(e.key as String).label} · `${code ?? '-'}` '
            '${c?.short ?? ''} (since ${s['since']}, ${s['count24h']} in 24 h)\n'
            '  - Meaning: ${c?.explain ?? '-'}\n'
            '  - Where to look: ${whereToLook[code] ?? 'HEALTH.md'}'
      ));
    }
  }
  rows.sort((a, b) => a.rank - b.rank);
  b.writeln('## Problems, worst first');
  b.writeln();
  if (rows.isEmpty) b.writeln('None.');
  for (final r in rows) {
    b.writeln(r.line);
  }
  b
    ..writeln()
    ..writeln('## Devices')
    ..writeln();
  for (final d in (j['devices'] as List).cast<Map<String, Object?>>()) {
    final perf = (d['performance'] as Map).cast<String, Object?>();
    b.writeln('- ${d['label']}: ${d['platform']} ${d['os']} ${d['model']}, version ${d['appVersion']} (build ${d['build']}, ${d['buildUUID']}), '
        'reported ${d['reportedAt']}, open p50 ${perf['openMsP50']} ms / p95 ${perf['openMsP95']} ms, hitches ${perf['hitches']}, '
        '${(d['crashes'] as List).length} crash report(s), ${(d['events'] as List).length} event(s)');
  }
  final crashes = [
    for (final d in (j['devices'] as List).cast<Map<String, Object?>>())
      for (final c in (d['crashes'] as List).cast<Map<String, Object?>>()) (d['label'], c)
  ];
  if (crashes.isNotEmpty) {
    b
      ..writeln()
      ..writeln('## Crashes');
    for (final (l, c) in crashes) {
      b.writeln();
      b.writeln('- $l · ${c['type']} at ${c['at']} (version ${c['appVersion']})');
      for (final f in (c['frames'] as List).cast<Map<String, Object?>>().take(8)) {
        b.writeln('  - ${f['image']}:${f['offset']}');
      }
    }
  }
  b
    ..writeln()
    ..writeln('## Firebase')
    ..writeln()
    ..writeln('- ${jsonEncode(j['firebase'])}')
    ..writeln()
    ..writeln('See `HEALTH.md` for every code, and the runbook in `CLAUDE.md`.');
  return b.toString();
}

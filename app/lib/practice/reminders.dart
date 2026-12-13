import 'dart:convert';
import 'dart:math';
import 'analytics.dart';
import 'content.dart';
import 'mock.dart';
import 'repo.dart';

/// A study reminder (14.1). [route] names the exact Practice screen it opens:
/// `today`, `daily`, `unit:<id>`, `formulas:<id>`, `question:<id>`, `mock:<paperId>`.
class Reminder {
  const Reminder({required this.template, required this.family, required this.text, required this.route, this.unit});
  final String template, family, text, route;

  /// The chapter named in [text], if any (for the six-hour rule).
  final String? unit;
  @override
  String toString() => '$template: $text -> $route';
}

/// A cue term (14.2): a real JEE term tied to the chapter its reminders open.
class CueTerm {
  const CueTerm({required this.term, required this.key, required this.unit});
  final String term, key, unit;
  bool inText(String s) => s.toLowerCase().contains(key.toLowerCase());
}

class ReminderTemplate {
  const ReminderTemplate(this.id, this.family, this.route, this.text, this.needs);
  final String id, family, route, text;
  final List<String> needs;
}

/// The template pool from `shared/notifications.json`.
class ReminderPool {
  ReminderPool._(this.templates, this.cueTemplates, this.cues);
  final List<ReminderTemplate> templates, cueTemplates;
  final List<CueTerm> cues;

  factory ReminderPool.parse(String json) {
    final j = jsonDecode(json) as Map<String, dynamic>;
    final ts = <ReminderTemplate>[];
    (j['families'] as Map<String, dynamic>).forEach((family, v) {
      final f = v as Map<String, dynamic>;
      final list = (f['templates'] as List).cast<String>();
      for (var i = 0; i < list.length; i++) {
        ts.add(ReminderTemplate('$family-$i', family, f['route'] as String, list[i], (f['needs'] as List).cast<String>()));
      }
    });
    final cl = (j['cueTemplates'] as List).cast<Map<String, dynamic>>();
    final cts = [for (var i = 0; i < cl.length; i++) ReminderTemplate('cue-$i', cl[i]['family'] as String, cl[i]['route'] as String, cl[i]['text'] as String, const [])];
    final cues = [
      for (final c in (j['cues'] as List).cast<Map<String, dynamic>>())
        CueTerm(term: c['term'] as String, key: c['key'] as String, unit: c['unit'] as String),
    ];
    return ReminderPool._(ts, cts, cues);
  }

  int get familyCount => templates.map((t) => t.family).toSet().length;
  CueTerm? cueByTerm(String? term) => term == null ? null : cues.where((c) => c.term == term).firstOrNull;
  static CueTerm? cueFor(String? term, ReminderPool pool) => pool.cueByTerm(term);
}

/// What this device's Practice data really holds, so every reminder names something that exists.
class ReminderFacts {
  const ReminderFacts({
    this.dailyUnits = const [],
    this.dailyCount = 8,
    this.unseenByUnit = const {},
    this.lastSeenDays = const {},
    this.wrongByUnit = const {},
    this.mocks = const [],
    this.streak = 0,
    this.left = 0,
  });
  final List<String> dailyUnits;
  final int dailyCount;
  final Map<String, int> unseenByUnit;
  final Map<String, int> lastSeenDays;
  final Map<String, String> wrongByUnit;
  final List<({String id, String title, int wrong})> mocks;
  final int streak, left;

  static Future<ReminderFacts> from(PracticeRepo repo, DateTime now) async {
    final c = repo.content;
    final attempts = await repo.db.select(repo.db.attempts).get();
    final today = dayIndex(now);
    final seen = <String>{};
    final last = <String, int>{};
    final wrong = <String, String>{};
    for (final a in attempts) {
      seen.add(a.questionId);
      final d = dayIndex(DateTime.fromMillisecondsSinceEpoch(a.at));
      if ((last[a.unitId] ?? -1) < d) last[a.unitId] = d;
      if (!a.correct) wrong[a.unitId] = a.questionId;
    }
    final unseen = <String, int>{};
    for (final u in c.units) {
      final n = c.forUnit(u.id).where((q) => !seen.contains(q.id)).length;
      if (n > 0) unseen[u.id] = n;
    }
    final lib = MockLibrary(c);
    final mocks = <({String id, String title, int wrong})>[];
    for (final m in await repo.mockHistory()) {
      final paper = lib.papers.where((p) => p.id == m.mockId).firstOrNull;
      if (paper == null || mocks.any((x) => x.id == paper.id)) continue;
      mocks.add((id: paper.id, title: paper.title, wrong: MockResult.fromDetail(paper, m.detail).wrong));
    }
    final snap = await repo.snapshot();
    final daily = c.dailySet(now);
    return ReminderFacts(
      dailyUnits: [for (final q in daily) q.unit],
      dailyCount: daily.length,
      unseenByUnit: unseen,
      lastSeenDays: {for (final e in last.entries) e.key: today - e.value},
      wrongByUnit: wrong,
      mocks: mocks,
      streak: snap.streak,
      left: max(0, snap.dailyGoal - snap.solvedToday),
    );
  }
}

/// What the writer remembers between reminders (stored under a neutral Practice setting).
class ReminderMemory {
  ReminderMemory({this.lastTemplate, Map<String, DateTime>? unitAt}) : unitAt = unitAt ?? {};
  String? lastTemplate;
  final Map<String, DateTime> unitAt;

  String toJson() => jsonEncode({'l': lastTemplate, 'u': {for (final e in unitAt.entries) e.key: e.value.millisecondsSinceEpoch}});
  static ReminderMemory fromJson(String? s) {
    if (s == null || s.isEmpty) return ReminderMemory();
    final j = jsonDecode(s) as Map<String, dynamic>;
    return ReminderMemory(
      lastTemplate: j['l'] as String?,
      unitAt: {for (final e in (j['u'] as Map<String, dynamic>).entries) e.key: DateTime.fromMillisecondsSinceEpoch(e.value as int)},
    );
  }
}

/// Fills templates with real data (14.1). Never the same template twice in a row; never the same chapter twice
/// within six hours; study reminders never contain the device's cue term, and pings always do (14.2).
class ReminderWriter {
  ReminderWriter(this.pool, this.content, {Random? random}) : _rnd = random ?? Random();
  final ReminderPool pool;
  final Content content;
  final Random _rnd;
  static const chapterGap = Duration(hours: 6);

  /// A real study reminder, or null when nothing fits right now.
  Reminder? study(ReminderFacts f, DateTime now, ReminderMemory mem, {CueTerm? cue}) {
    final options = <Reminder>[];
    for (final t in pool.templates) {
      if (t.id == mem.lastTemplate) continue;
      for (final r in _fills(t, f)) {
        if (cue != null && cue.inText(r.text)) continue;
        if (r.unit != null && _recent(mem, r.unit!, now)) continue;
        options.add(r);
      }
    }
    if (options.isEmpty) return null;
    // Pick a family first, so families with many possible fills do not crowd out the rest.
    final families = options.map((r) => r.family).toSet().toList()..sort();
    final fam = families[_rnd.nextInt(families.length)];
    final inFam = options.where((r) => r.family == fam).toList();
    return _remember(inFam[_rnd.nextInt(inFam.length)], now, mem);
  }

  /// A ping: always carries [cue]; opens that cue's chapter. The cue templates name no chapter, so the
  /// six-hour rule (which is about chapter names on screen) never blocks a ping.
  Reminder ping(ReminderFacts f, DateTime now, ReminderMemory mem, CueTerm cue) {
    final ts = pool.cueTemplates.where((t) => t.id != mem.lastTemplate).toList();
    final t = ts[_rnd.nextInt(ts.length)];
    final n = min(10, f.unseenByUnit[cue.unit] ?? content.forUnit(cue.unit).length);
    final text = t.text.replaceAll('{cue}', cue.term).replaceAll('{n}', '$n');
    return _remember(Reminder(template: t.id, family: t.family, text: text, route: '${t.route}:${cue.unit}'), now, mem);
  }

  bool _recent(ReminderMemory mem, String unit, DateTime now) {
    final at = mem.unitAt[unit];
    return at != null && now.difference(at) < chapterGap;
  }

  Reminder _remember(Reminder r, DateTime now, ReminderMemory mem) {
    mem.lastTemplate = r.template;
    if (r.unit != null) mem.unitAt[r.unit!] = now;
    mem.unitAt.removeWhere((_, at) => now.difference(at) >= chapterGap);
    return r;
  }

  List<String> _topics(String unitId) => [for (final t in content.unitById[unitId]?.topics ?? const <String>[]) if (t.length <= 40) t];

  Iterable<Reminder> _fills(ReminderTemplate t, ReminderFacts f) sync* {
    String fill(String unit, {int n = 0, int days = 0, String topic = '', String mock = '', int wrong = 0}) => t.text
        .replaceAll('{chapter}', content.unitById[unit]?.name ?? '')
        .replaceAll('{n}', '$n')
        .replaceAll('{days}', '$days')
        .replaceAll('{streak}', '${f.streak}')
        .replaceAll('{left}', '${f.left}')
        .replaceAll('{topic}', topic)
        .replaceAll('{mock}', mock)
        .replaceAll('{wrong}', '$wrong');
    final named = t.text.contains('{chapter}');
    Reminder r(String text, String route, String? unit) =>
        Reminder(template: t.id, family: t.family, text: text, route: route, unit: named ? unit : null);
    switch (t.family) {
      case 'daily':
        for (final u in f.dailyUnits.toSet()) {
          yield r(fill(u, n: f.dailyCount), 'daily', u);
        }
      case 'solution':
        for (final e in f.wrongByUnit.entries) {
          yield r(fill(e.key), 'question:${e.value}', e.key);
        }
      case 'revision':
        for (final e in f.lastSeenDays.entries) {
          if (e.value >= 3) yield r(fill(e.key, days: e.value), 'unit:${e.key}', e.key);
        }
      case 'mock':
        for (final m in f.mocks) {
          if (t.text.contains('{wrong}') && m.wrong == 0) continue;
          yield r(fill('', mock: m.title, wrong: m.wrong), 'mock:${m.id}', null);
        }
      case 'formula':
        for (final u in content.units) {
          if (u.formulas.isEmpty) continue;
          for (final topic in _topics(u.id)) {
            yield r(fill(u.id, topic: topic), 'formulas:${u.id}', u.id);
          }
        }
      case 'streak':
        if (f.left > 0 && (f.streak >= 2 || !t.text.contains('{streak}'))) yield r(fill(''), 'today', null);
      case 'chapter':
        for (final e in f.unseenByUnit.entries) {
          yield r(fill(e.key, n: min(10, e.value)), 'unit:${e.key}', e.key);
        }
      case 'concept':
        for (final u in content.units) {
          for (final topic in _topics(u.id)) {
            yield r(fill(u.id, topic: topic), 'unit:${u.id}', u.id);
          }
        }
    }
  }
}

/// One ping per burst (14.1): a line that arrives after 10 quiet minutes pings; lines inside a burst do not;
/// never more than 6 pings an hour.
class PingGate {
  DateTime? _lastArrival;
  final List<DateTime> _pings = [];
  static const quiet = Duration(minutes: 10);
  static const perHour = 6;

  bool arrive(DateTime now) {
    final calm = _lastArrival == null || now.difference(_lastArrival!) >= quiet;
    _lastArrival = now;
    _pings.removeWhere((t) => now.difference(t) >= const Duration(hours: 1));
    if (!calm || _pings.length >= perHour) return false;
    _pings.add(now);
    return true;
  }
}

import 'package:flutter/widgets.dart';

import '../../practice/analytics.dart';
import '../../practice/content.dart';
import '../../practice/repo.dart';
import '../theme.dart';
import '../widgets/book.dart';
import '../widgets/card.dart';
import '../widgets/keycap.dart';
import '../../design/tokens.g.dart';
import 'placeholder.dart';

String _duration(int ms) {
  final m = ms ~/ 60000;
  if (m < 60) return '$m min';
  return '${m ~/ 60} h ${m % 60} min';
}

/// Stats (6.2, 6.6): daily heatmap, accuracy by chapter, time spent, weak topics. Built only from real attempts.
class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key, required this.content, this.repo, required this.now, required this.onStartSet});
  final Content content;
  final PracticeRepo? repo;
  final DateTime now;
  final void Function(String title, List<Question> qs) onStartSet;
  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  StatsSummary? summary;
  Map<String, UnitStats> units = const {};
  List<String> weak = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final r = widget.repo;
    if (r == null) return;
    final s = await r.stats();
    final u = await r.unitStats();
    final w = await r.weakUnits();
    if (mounted) {
      setState(() {
        summary = s;
        units = u;
        weak = w;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = summary;
    if (s == null || s.solved == 0) {
      return const SectionEmpty(title: 'Stats', emptyTitle: 'Stats start with your first question',
          line: 'Accuracy by chapter, time spent and weak topics build up from real attempts.');
    }
    final rw = context.rw;
    final t = rw.type;
    // Four figures in a row on a desk; two by two on a phone.
    final narrow = MediaQuery.sizeOf(context).width < 600;
    Widget tile(String label, String value) => RwCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: t.aside, maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 4),
            Text(value, style: t.title1, maxLines: 1, softWrap: false, overflow: TextOverflow.fade),
          ]),
        );
    final tiles = [
      tile('Questions solved', '${s.solved}'),
      tile('Accuracy', '${(s.accuracy * 100).round()}%'),
      tile('Time spent', _duration(s.timeMs)),
      tile('Days practised', '${s.days}'),
    ];
    return ListView(padding: narrow ? const EdgeInsets.fromLTRB(16, 20, 16, 32) : const EdgeInsets.fromLTRB(40, 32, 40, 40), children: [
      const PageHead('Stats', standfirst: 'Every figure here comes from questions you actually answered.'),
      LayoutBuilder(builder: (context, c) {
        final per = narrow ? 2 : 4;
        final w = (c.maxWidth - 12 * (per - 1)) / per;
        return Wrap(spacing: 12, runSpacing: 12, children: [for (final x in tiles) SizedBox(width: w, child: x)]);
      }),
      const SizedBox(height: 24),
      Text('Daily questions', style: t.figure(24)),
      const SizedBox(height: 12),
      RwCard(child: Heatmap(perDaySubject: s.perDaySubject, today: dayIndex(widget.now))),
      if (weak.isNotEmpty) ...[
        const SizedBox(height: 24),
        Text('Fix next', style: t.figure(24)),
        const SizedBox(height: 12),
        Wrap(spacing: 12, runSpacing: 12, children: [
          for (final id in weak)
            SizedBox(
              width: 300,
              child: RwCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(widget.content.unitById[id]?.name ?? id, style: t.bodyEmph, maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 4),
                  Text('${(units[id]!.accuracy * 100).round()}% over ${units[id]!.attempted} · ${proficiencyLabels[units[id]!.level]}', style: t.callout),
                  const SizedBox(height: 12),
                  Keycap(
                    key: ValueKey('fix-$id'),
                    label: '10 questions',
                    size: Keycaps.s,
                    onPressed: () async {
                      final qs = await widget.repo!.fixSet(id);
                      widget.onStartSet(widget.content.unitById[id]?.name ?? 'Fix next', qs);
                    },
                  ),
                ]),
              ),
            ),
        ]),
      ],
      const SizedBox(height: 24),
      Text('Accuracy by chapter', style: t.figure(24)),
      const SizedBox(height: 12),
      for (final sub in widget.content.subjects)
        for (final u in sub.units.where((u) => units.containsKey(u.id))) _UnitRow(unit: u, stats: units[u.id]!),
    ]);
  }
}

class _UnitRow extends StatelessWidget {
  const _UnitRow({required this.unit, required this.stats});
  final Unit unit;
  final UnitStats stats;
  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    final h = rw.p.hue(subjectHue(unit.subjectId));
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(children: [
        SizedBox(width: 280, child: Text(unit.name, style: rw.type.body, maxLines: 1, overflow: TextOverflow.ellipsis)),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              height: 8,
              child: Stack(children: [
                Container(color: rw.p.paperSunken),
                FractionallySizedBox(widthFactor: stats.accuracy.clamp(0.0, 1.0), child: Container(color: h.text.withValues(alpha: 0.8))),
              ]),
            ),
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: 220,
          child: Text('${(stats.accuracy * 100).round()}% · ${stats.attempted} solved · ${proficiencyLabels[stats.level]}',
              style: rw.type.callout, textAlign: TextAlign.end),
        ),
      ]),
    );
  }
}

/// GitHub-style heatmap of the last 26 weeks, each day in the colour of the subject practised most (6.6).
class Heatmap extends StatelessWidget {
  const Heatmap({super.key, required this.perDaySubject, required this.today, this.weeks});
  final Map<int, Map<String, int>> perDaySubject;
  final int today;

  /// Columns to show; by default as many whole weeks as fit, up to a year.
  final int? weeks;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
      builder: (context, box) => _grid(context, weeks ?? (box.maxWidth.isFinite ? ((box.maxWidth + 4) ~/ 18).clamp(8, 53) : 26)));

  Widget _grid(BuildContext context, int weeks) {
    final p = context.pal;
    // Day 0 (1970-01-01) was a Thursday; columns run Monday to Sunday.
    final weekday = (today + 3) % 7; // 0 = Monday
    final start = today - weekday - (weeks - 1) * 7;
    Color cell(int d) {
      final m = perDaySubject[d];
      if (d > today) return const Color(0x00000000);
      if (m == null || m.isEmpty) return p.paperSunken;
      final top = (m.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).first;
      final n = m.values.fold(0, (a, b) => a + b);
      final h = p.hue(subjectHue(top.key));
      return n >= 10 ? h.c700 : (n >= 5 ? h.c500 : h.c100);
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        reverse: true,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var w = 0; w < weeks; w++)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Column(children: [
                for (var d = 0; d < 7; d++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Container(
                      key: ValueKey('heat-${start + w * 7 + d}'),
                      width: 14,
                      height: 14,
                      decoration: ShapeDecoration(color: cell(start + w * 7 + d), shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(4))),
                    ),
                  ),
              ]),
            ),
        ]),
      ),
      const SizedBox(height: 8),
      Wrap(spacing: 16, children: [
        for (final s in const [('physics', 'Physics'), ('chemistry', 'Chemistry'), ('maths', 'Maths')])
          Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 10, height: 10, decoration: ShapeDecoration(color: p.hue(subjectHue(s.$1)).c500, shape: const CircleBorder())),
            const SizedBox(width: 6),
            Text(s.$2, style: context.type.caption),
          ]),
        Text('Lighter: under 5 · darker: 10 or more', style: context.type.caption),
      ]),
    ]);
  }
}

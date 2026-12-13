import 'package:flutter/widgets.dart';

import '../../practice/analytics.dart';
import '../../practice/content.dart';
import '../../practice/repo.dart';
import '../theme.dart';
import '../widgets/card.dart';
import '../widgets/marks.dart';

/// Chapters (6.2): the official units per subject with question counts and a proficiency level from real attempts.
class ChaptersScreen extends StatelessWidget {
  const ChaptersScreen({super.key, required this.content, this.onOpen, this.repo});
  final Content content;
  final PracticeRepo? repo;
  final ValueChanged<Unit>? onOpen;

  @override
  Widget build(BuildContext context) {
    if (repo == null) return _build(context, const {});
    return FutureBuilder<Map<String, UnitStats>>(
      future: repo!.unitStats(),
      builder: (context, snap) => _build(context, snap.data ?? const {}),
    );
  }

  Widget _build(BuildContext context, Map<String, UnitStats> stats) {
    final t = context.type;
    return LayoutBuilder(builder: (context, box) {
      final wide = box.maxWidth >= 760;
      final cols = box.maxWidth >= 1100 ? 3 : (wide ? 2 : 1);
      final pad = wide ? 40.0 : 16.0;
      return CustomScrollView(slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(pad, wide ? 32 : 16, pad, 8),
          sliver: SliverToBoxAdapter(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Chapters', style: t.title1),
              const SizedBox(height: 4),
              Text('${content.units.length} units from the JEE Main 2026 syllabus.', style: t.callout),
            ]),
          ),
        ),
        for (final s in content.subjects) ...[
          SliverPadding(
            padding: EdgeInsets.fromLTRB(pad, 24, pad, 12),
            sliver: SliverToBoxAdapter(
              child: Align(
                alignment: Alignment.centerLeft,
                child: Highlight(active: true, instant: true, hue: subjectHue(s.id), child: Text(s.name, style: t.title2)),
              ),
            ),
          ),
          SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: pad),
            sliver: SliverGrid(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: cols, mainAxisSpacing: 12, crossAxisSpacing: 12, mainAxisExtent: 96),
              delegate: SliverChildBuilderDelegate(
                (context, i) => _UnitTile(unit: s.units[i], count: content.forUnit(s.units[i].id).length, stats: stats[s.units[i].id], onTap: onOpen),
                childCount: s.units.length,
              ),
            ),
          ),
        ],
        const SliverToBoxAdapter(child: SizedBox(height: 40)),
      ]);
    });
  }
}

class _UnitTile extends StatelessWidget {
  const _UnitTile({required this.unit, required this.count, this.stats, this.onTap});
  final Unit unit;
  final int count;
  final UnitStats? stats;
  final ValueChanged<Unit>? onTap;
  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final h = context.pal.hue(subjectHue(unit.subjectId));
    return GestureDetector(
      onTap: onTap == null ? null : () => onTap!(unit),
      child: RwCard(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(width: 4, height: 64, decoration: BoxDecoration(color: h.c500, borderRadius: BorderRadius.circular(2))),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(unit.name, style: t.bodyEmph, maxLines: 2, overflow: TextOverflow.ellipsis),
              const Spacer(),
              Text(
                stats == null
                    ? '$count questions · ${unit.topics.length} topics · Not started'
                    : '${stats!.attempted} answered · ${(stats!.accuracy * 100).round()}% correct · ${proficiencyLabels[stats!.level]}',
                style: t.caption,
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

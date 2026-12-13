import 'package:flutter/widgets.dart';

import '../../practice/analytics.dart';
import '../../practice/content.dart';
import '../../practice/repo.dart';
import '../theme.dart';
import '../widgets/book.dart';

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
              PageHead('Chapters', standfirst: '${content.units.length} units from the JEE Main 2026 syllabus.'),
            ]),
          ),
        ),
        for (final s in content.subjects) ...[
          SliverPadding(
            padding: EdgeInsets.fromLTRB(pad, 24, pad, 12),
            sliver: SliverToBoxAdapter(
              child: Align(
                alignment: Alignment.centerLeft,
                child: Row(children: [
                  Text(s.name.toLowerCase(), style: t.label.copyWith(fontSize: 16, color: context.pal.hue(subjectHue(s.id)).text)),
                  const SizedBox(width: 12),
                  Text('${s.units.length} chapters', style: t.aside),
                ]),
              ),
            ),
          ),
          SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: pad),
            sliver: SliverGrid(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: cols, mainAxisSpacing: 0, crossAxisSpacing: 40, mainAxisExtent: 78),
              delegate: SliverChildBuilderDelegate(
                (context, i) => _UnitTile(index: i + 1, unit: s.units[i], count: content.forUnit(s.units[i].id).length, stats: stats[s.units[i].id], onTap: onOpen),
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
  const _UnitTile({required this.index, required this.unit, required this.count, this.stats, this.onTap});
  final int index;
  final Unit unit;
  final int count;
  final UnitStats? stats;
  final ValueChanged<Unit>? onTap;
  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    final t = rw.type;
    final started = stats != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap == null ? null : () => onTap!(unit),
      child: DecoratedBox(
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: rw.p.inkFaint.withValues(alpha: 0.35), width: 0.8))),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(0, 12, 0, 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 36, child: Text('$index', style: t.figure(22).copyWith(color: rw.p.inkFaint))),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(unit.name, style: t.body.copyWith(fontSize: 16), maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 4),
                Text(
                  !started
                      ? '$count questions · ${unit.topics.length} topics · Not started'
                      : '${stats!.attempted} answered · ${(stats!.accuracy * 100).round()}% correct · ${proficiencyLabels[stats!.level]}',
                  style: t.aside,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ]),
            ),
            if (started)
              Padding(
                padding: const EdgeInsets.only(top: 4, left: 8),
                child: PencilBubble(filled: true, size: 12, seed: index),
              ),
          ]),
        ),
      ),
    );
  }
}

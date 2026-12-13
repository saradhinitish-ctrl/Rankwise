import 'package:flutter/widgets.dart';

import '../../design/tokens.g.dart';
import '../../practice/content.dart';
import '../../practice/repo.dart';
import '../theme.dart';
import '../widgets/card.dart';
import '../widgets/filter_pill.dart';
import '../widgets/keycap.dart';

const difficultyLabels = {1: 'Easy', 2: 'Medium', 3: 'Hard'};

/// Practice (6.2): build a set by subject, chapter, difficulty, type and unattempted only.
class PracticeScreen extends StatefulWidget {
  const PracticeScreen({super.key, required this.content, this.repo, required this.onStart});
  final Content content;
  final PracticeRepo? repo;
  final void Function(String title, List<Question> qs) onStart;
  @override
  State<PracticeScreen> createState() => PracticeScreenState();
}

class PracticeScreenState extends State<PracticeScreen> {
  PracticeFilter filter = const PracticeFilter();
  Set<String> attempted = const {};

  @override
  void initState() {
    super.initState();
    widget.repo?.attemptedIds().then((a) {
      if (mounted) setState(() => attempted = a);
    });
  }

  void _set(PracticeFilter f) => setState(() => filter = f);

  String _title() {
    if (filter.unitId != null) return widget.content.unitById[filter.unitId]!.name;
    if (filter.subjectId != null) return widget.content.subjects.firstWhere((s) => s.id == filter.subjectId).name;
    return 'Practice set';
  }

  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    final t = rw.type;
    final c = widget.content;
    final matches = filter.apply(c, attempted);
    Widget group(String label, List<Widget> pills) => Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: t.caption),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: pills),
          ]),
        );
    final subject = filter.subjectId == null ? null : c.subjects.firstWhere((s) => s.id == filter.subjectId);
    return ListView(padding: const EdgeInsets.fromLTRB(40, 32, 40, 40), children: [
      Text('Practice', style: t.title1),
      const SizedBox(height: 4),
      Text('Pick what to work on. Every question has a full worked solution.', style: t.callout),
      const SizedBox(height: 20),
      RwCard(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          group('Subject', [
            FilterPill(key: const ValueKey('f-subject-all'), label: 'All', selected: filter.subjectId == null,
                onTap: () => _set(filter.copyWith(subjectId: () => null, unitId: () => null))),
            for (final s in c.subjects)
              FilterPill(key: ValueKey('f-subject-${s.id}'), label: s.name, selected: filter.subjectId == s.id,
                  onTap: () => _set(filter.copyWith(subjectId: () => s.id, unitId: () => null))),
          ]),
          if (subject != null)
            group('Chapter', [
              FilterPill(key: const ValueKey('f-unit-all'), label: 'All chapters', selected: filter.unitId == null,
                  onTap: () => _set(filter.copyWith(unitId: () => null))),
              for (final u in subject.units)
                FilterPill(key: ValueKey('f-unit-${u.id}'), label: u.name, selected: filter.unitId == u.id,
                    onTap: () => _set(filter.copyWith(unitId: () => u.id))),
            ]),
          group('Difficulty', [
            FilterPill(label: 'Any', selected: filter.difficulty == null, onTap: () => _set(filter.copyWith(difficulty: () => null))),
            for (final d in difficultyLabels.entries)
              FilterPill(key: ValueKey('f-diff-${d.key}'), label: d.value, selected: filter.difficulty == d.key,
                  onTap: () => _set(filter.copyWith(difficulty: () => d.key))),
          ]),
          group('Type', [
            FilterPill(label: 'Any', selected: filter.kind == null, onTap: () => _set(filter.copyWith(kind: () => null))),
            FilterPill(key: const ValueKey('f-kind-mcq'), label: 'Single correct', selected: filter.kind == 'mcq',
                onTap: () => _set(filter.copyWith(kind: () => 'mcq'))),
            FilterPill(key: const ValueKey('f-kind-num'), label: 'Numerical', selected: filter.kind == 'num',
                onTap: () => _set(filter.copyWith(kind: () => 'num'))),
          ]),
          group('Show', [
            FilterPill(key: const ValueKey('f-unattempted'), label: 'Unattempted only', selected: filter.unattemptedOnly,
                onTap: () => _set(filter.copyWith(unattemptedOnly: !filter.unattemptedOnly))),
          ]),
        ]),
      ),
      const SizedBox(height: 20),
      Row(children: [
        Expanded(
          child: Text(
            matches.isEmpty ? 'No questions match these filters.' : '${matches.length} question${matches.length == 1 ? '' : 's'} match',
            key: const ValueKey('f-count'),
            style: t.bodyEmph,
          ),
        ),
        Keycap(
          key: const ValueKey('f-start'),
          label: 'Start ${matches.length > 20 ? 20 : matches.length}',
          size: Keycaps.l,
          onPressed: matches.isEmpty ? null : () => widget.onStart(_title(), matches.take(20).toList()),
        ),
      ]),
      const SizedBox(height: 8),
      Text('Sets are capped at 20 questions; start again for the next 20.', style: t.caption),
    ]);
  }
}

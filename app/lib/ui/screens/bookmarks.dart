import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';

import '../../design/tokens.g.dart';
import '../../practice/content.dart';
import '../../practice/repo.dart';
import '../theme.dart';
import '../widgets/card.dart';
import '../widgets/keycap.dart';
import '../widgets/math_text.dart';
import '../widgets/subject_chip.dart';
import 'placeholder.dart';

/// Bookmarks (6.2): questions saved while practising, newest first.
class BookmarksScreen extends StatefulWidget {
  const BookmarksScreen({super.key, required this.content, this.repo, required this.onStart});
  final Content content;
  final PracticeRepo? repo;
  final void Function(String title, List<Question> qs) onStart;
  @override
  State<BookmarksScreen> createState() => _BookmarksScreenState();
}

class _BookmarksScreenState extends State<BookmarksScreen> {
  List<Question>? items;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final b = await widget.repo?.bookmarked() ?? const <Question>[];
    if (mounted) setState(() => items = b);
  }

  @override
  Widget build(BuildContext context) {
    final list = items;
    if (list == null || list.isEmpty) {
      return const SectionEmpty(title: 'Bookmarks', emptyTitle: 'No bookmarks yet',
          line: 'Bookmark a question while you practise and it waits for you here.');
    }
    final rw = context.rw;
    final t = rw.type;
    final c = widget.content;
    return ListView(padding: const EdgeInsets.fromLTRB(40, 32, 40, 40), children: [
      Row(children: [
        Expanded(child: Text('Bookmarks', style: t.title1)),
        Keycap(key: const ValueKey('bm-all'), label: 'Practise all ${list.length}', size: Keycaps.m, onPressed: () => widget.onStart('Bookmarks', list)),
      ]),
      const SizedBox(height: 20),
      for (final q in list)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: GestureDetector(
            key: ValueKey('bm-${q.id}'),
            onTap: () => widget.onStart('Bookmarks', [q, ...list.where((x) => x != q)]),
            child: RwCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  SubjectChip(subjectId: c.unitById[q.unit]!.subjectId, label: c.subjects.firstWhere((s) => s.id == c.unitById[q.unit]!.subjectId).name),
                  const SizedBox(width: 8),
                  Expanded(child: Text(c.unitById[q.unit]!.name, style: t.callout, maxLines: 1, overflow: TextOverflow.ellipsis)),
                  GestureDetector(
                    key: ValueKey('bm-remove-${q.id}'),
                    onTap: () async {
                      await widget.repo?.setBookmark(q.id, false);
                      _load();
                    },
                    child: Icon(Icons.bookmark_remove_rounded, size: 20, color: rw.p.inkSoft, semanticLabel: 'Remove bookmark'),
                  ),
                ]),
                const SizedBox(height: 8),
                MathText(q.stem, style: t.body),
              ]),
            ),
          ),
        ),
    ]);
  }
}

import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';

import '../practice/content.dart';
import '../practice/progress.dart';
import 'screens/chapters.dart';
import 'screens/design_sheet.dart';
import 'screens/formula_sheets.dart';
import 'screens/placeholder.dart';
import 'screens/settings.dart';
import 'screens/today.dart';
import 'theme.dart';
import 'widgets/marks.dart';
import 'widgets/paper.dart';

enum Section { today, chapters, formulas, practice, tests, bookmarks, stats, settings }

const sectionLabels = {
  Section.today: 'Today',
  Section.chapters: 'Chapters',
  Section.formulas: 'Formula Sheets',
  Section.practice: 'Practice',
  Section.tests: 'Tests',
  Section.bookmarks: 'Bookmarks',
  Section.stats: 'Stats',
  Section.settings: 'Settings',
};

const sectionIcons = {
  Section.today: Icons.wb_sunny_rounded,
  Section.chapters: Icons.menu_book_rounded,
  Section.formulas: Icons.functions_rounded,
  Section.practice: Icons.edit_note_rounded,
  Section.tests: Icons.timer_rounded,
  Section.bookmarks: Icons.bookmark_rounded,
  Section.stats: Icons.insights_rounded,
  Section.settings: Icons.settings_rounded,
};

/// The Practice shell (6.2): sidebar on wide windows (Mac), bottom tabs on narrow ones (Android).
class PracticeShell extends StatefulWidget {
  const PracticeShell({super.key, required this.content, required this.appearance, required this.onAppearance,
      this.now, this.initial = Section.today, this.progress = ProgressSnapshot.fresh});
  final Content content;
  final Appearance appearance;
  final ValueChanged<Appearance> onAppearance;
  final DateTime? now;
  final Section initial;
  final ProgressSnapshot progress;
  @override
  State<PracticeShell> createState() => _PracticeShellState();
}

class _PracticeShellState extends State<PracticeShell> {
  late Section section = widget.initial;
  bool designSheet = false;
  late int dailyGoal = widget.progress.dailyGoal;

  Widget _body() {
    if (designSheet) return const DesignSheet();
    final now = widget.now ?? DateTime.now();
    final progress = ProgressSnapshot(
      streak: widget.progress.streak, solvedToday: widget.progress.solvedToday, solvedTotal: widget.progress.solvedTotal,
      dailyGoal: dailyGoal, lastUnitId: widget.progress.lastUnitId, leftInLastUnit: widget.progress.leftInLastUnit,
      revisionDue: widget.progress.revisionDue);
    return switch (section) {
      Section.today => TodayScreen(content: widget.content, progress: progress, now: now),
      Section.chapters => ChaptersScreen(content: widget.content),
      Section.formulas => FormulaSheetsScreen(content: widget.content),
      Section.practice => const SectionEmpty(title: 'Practice', emptyTitle: 'Pick a chapter to practise',
          line: 'Filter by subject, chapter, difficulty and type, or start today\'s set from Today.'),
      Section.tests => const SectionEmpty(title: 'Tests', emptyTitle: 'No tests taken yet',
          line: 'Full JEE Main and BITSAT mocks with the real timing and marking.'),
      Section.bookmarks => const SectionEmpty(title: 'Bookmarks', emptyTitle: 'No bookmarks yet',
          line: 'Bookmark a question while you practise and it waits for you here.'),
      Section.stats => const SectionEmpty(title: 'Stats', emptyTitle: 'Stats start with your first question',
          line: 'Accuracy by chapter, time spent and weak topics build up from real attempts.'),
      Section.settings => SettingsScreen(
          appearance: widget.appearance,
          onAppearance: widget.onAppearance,
          dailyGoal: dailyGoal,
          onDailyGoal: (g) => setState(() => dailyGoal = g),
          onOpenDesignSheet: () => setState(() => designSheet = true),
        ),
    };
  }

  void _go(Section s) => setState(() {
        section = s;
        designSheet = false;
      });

  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    return LayoutBuilder(builder: (context, box) {
      final wide = box.maxWidth >= 720;
      final body = Paper(child: KeyedSubtree(key: ValueKey(designSheet ? 'sheet' : section.name), child: _body()));
      if (wide) {
        return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(width: 232, child: _Sidebar(current: designSheet ? null : section, onSelect: _go)),
          Container(width: 1, color: rw.p.rule),
          Expanded(child: body),
        ]);
      }
      return Column(children: [
        Expanded(child: body),
        _BottomTabs(current: section, onSelect: _go),
      ]);
    });
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.current, required this.onSelect});
  final Section? current;
  final ValueChanged<Section> onSelect;
  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    final t = rw.type;
    Widget item(Section s) {
      final active = s == current;
      return Semantics(
        selected: active,
        button: true,
        child: GestureDetector(
          key: ValueKey('nav-${s.name}'),
          behavior: HitTestBehavior.opaque,
          onTap: () => onSelect(s),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(children: [
              Icon(sectionIcons[s], size: 17, color: active ? rw.p.skyText : rw.p.inkSoft),
              const SizedBox(width: 12),
              Flexible(
                child: Highlight(active: active, child: Text(sectionLabels[s]!, style: active ? t.bodyEmph : t.body, maxLines: 1)),
              ),
            ]),
          ),
        ),
      );
    }

    return Paper(
      color: rw.p.paperSunken,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 28, 12, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
            child: Row(children: [
              const _Logo(size: 28),
              const SizedBox(width: 10),
              Text('Rankwise', style: t.title2),
            ]),
          ),
          for (final s in Section.values.where((s) => s != Section.settings)) item(s),
          const Spacer(),
          item(Section.settings),
        ]),
      ),
    );
  }
}

class _BottomTabs extends StatelessWidget {
  const _BottomTabs({required this.current, required this.onSelect});
  final Section current;
  final ValueChanged<Section> onSelect;
  static const tabs = [Section.today, Section.chapters, Section.practice, Section.tests, Section.stats, Section.settings];
  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    return Paper(
      color: rw.p.paperSunken,
      child: DecoratedBox(
        decoration: BoxDecoration(border: Border(top: BorderSide(color: rw.p.rule))),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 64,
            child: Row(children: [
              for (final s in tabs)
                Expanded(
                  child: GestureDetector(
                    key: ValueKey('tab-${s.name}'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onSelect(s),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Highlight(active: s == current, child: Icon(sectionIcons[s], size: 22, color: s == current ? rw.p.skyText : rw.p.inkSoft)),
                      const SizedBox(height: 4),
                      Text(sectionLabels[s]!, style: rw.type.caption.copyWith(color: s == current ? rw.p.ink : rw.p.inkSoft)),
                    ]),
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// The app mark (5.5): a sky keycap with a white rounded zig-zag ending in a marigold star.
class _Logo extends StatelessWidget {
  const _Logo({this.size = 28});
  final double size;
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _LogoPainter(context.pal.primary, context.pal.sky700, context.pal.marigold500));
}

class _LogoPainter extends CustomPainter {
  _LogoPainter(this.face, this.lip, this.star);
  final Color face, lip, star;
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 28;
    canvas.scale(s);
    canvas.drawRSuperellipse(RSuperellipse.fromRectAndRadius(const Rect.fromLTWH(0, 2, 28, 26), const Radius.circular(8)), Paint()..color = lip);
    canvas.drawRSuperellipse(RSuperellipse.fromRectAndRadius(const Rect.fromLTWH(0, 0, 28, 26), const Radius.circular(8)), Paint()..color = face);
    final zig = Path()
      ..moveTo(6, 19)
      ..lineTo(11, 13)
      ..lineTo(15, 16)
      ..lineTo(20, 9);
    canvas.drawPath(zig, Paint()
      ..color = const Color(0xFFFFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round);
    canvas.drawCircle(const Offset(21.5, 7.5), 3, Paint()..color = star);
  }

  @override
  bool shouldRepaint(_LogoPainter o) => o.face != face;
}

import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';

import '../practice/content.dart';
import '../practice/repo.dart';
import '../vault/entry_gate.dart';
import '../design/tokens.g.dart';
import '../practice/progress.dart';
import 'screens/chapters.dart';
import 'screens/design_sheet.dart';
import 'screens/formula_sheets.dart';
import 'screens/question.dart';
import 'screens/settings.dart';
import 'screens/tests.dart';
import 'screens/stats.dart';
import 'screens/bookmarks.dart';
import 'screens/practice_filters.dart';
import 'screens/today.dart';
import '../practice/mock.dart';
import 'theme.dart';
import 'widgets/keycap.dart';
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
      this.now, this.initial = Section.today, this.progress = ProgressSnapshot.fresh, this.repo, this.onEntry, this.onOpen, this.routes});
  final Content content;
  final PracticeRepo? repo;
  final Future<EntryOutcome> Function(String typed, {bool reset})? onEntry;
  final void Function(EntryOutcome outcome)? onOpen;
  final ValueListenable<String?>? routes;
  final Appearance appearance;
  final ValueChanged<Appearance> onAppearance;
  final DateTime? now;
  final Section initial;
  final ProgressSnapshot progress;
  @override
  State<PracticeShell> createState() => PracticeShellState();
}

class PracticeShellState extends State<PracticeShell> {
  late Section section = widget.initial;
  bool designSheet = false;
  late int dailyGoal = widget.progress.dailyGoal;
  late ProgressSnapshot progress = widget.progress;
  late final MockLibrary mocks = MockLibrary(widget.content);

  /// The question run in progress, shown in place of the section until it is closed.
  Widget? session;
  String? sessionKey;

  @override
  void initState() {
    super.initState();
    _refresh();
    _loadReminder();
    widget.routes?.addListener(_routed);
    if (widget.routes?.value != null) WidgetsBinding.instance.addPostFrameCallback((_) => _routed());
  }

  @override
  void dispose() {
    widget.routes?.removeListener(_routed);
    super.dispose();
  }

  void _routed() {
    final r = widget.routes?.value;
    if (r != null) unawaited(openRoute(r));
  }

  /// The minute of the day for the daily study reminder (null: off). Stored in Practice settings.
  int? reminderMinute = 18 * 60;
  String? formulaUnit;

  Future<void> _loadReminder() async {
    final v = await widget.repo?.db.setting('reminderTime');
    if (v != null && mounted) setState(() => reminderMinute = v.isEmpty ? null : int.tryParse(v));
  }

  /// Opens the exact screen a study reminder names (14.1): `today`, `daily`, `unit:<id>`, `formulas:<id>`,
  /// `question:<id>`, `mock:<paperId>`. Unknown routes land on Today.
  Future<void> openRoute(String route) async {
    final i = route.indexOf(':');
    final kind = i < 0 ? route : route.substring(0, i);
    final arg = i < 0 ? '' : route.substring(i + 1);
    final c = widget.content;
    switch (kind) {
      case 'daily':
        _go(Section.today);
        startSession('Daily practice set', c.dailySet(widget.now ?? DateTime.now()), 'daily');
      case 'unit' when c.unitById[arg] != null:
        _go(Section.chapters);
        await _startUnit(c.unitById[arg]!);
      case 'formulas' when c.unitById[arg] != null:
        _go(Section.formulas);
        setState(() => formulaUnit = arg);
      case 'question':
        final q = c.questions.where((q) => q.id == arg).firstOrNull;
        if (q == null) return _go(Section.today);
        _go(Section.chapters);
        startSession(c.unitById[q.unit]?.name ?? 'Question', [q], 'practice');
      case 'mock':
        final paper = mocks.papers.where((p) => p.id == arg).firstOrNull;
        final rec = (await widget.repo?.mockHistory())?.where((m) => m.mockId == arg).firstOrNull;
        if (paper == null || rec == null) return _go(Section.tests);
        _go(Section.tests);
        showResult(paper, MockResult.fromDetail(paper, rec.detail));
      default:
        _go(Section.today);
    }
  }

  Future<void> _refresh() async {
    final r = widget.repo;
    if (r == null) return;
    final snap = await r.snapshot();
    if (mounted) {
      setState(() {
        progress = snap;
        dailyGoal = snap.dailyGoal;
      });
    }
  }

  void startSession(String title, List<Question> qs, String mode) {
    setState(() {
      sessionKey = '$mode-${DateTime.now().microsecondsSinceEpoch}';
      session = QuestionSession(
        title: title,
        questions: qs,
        content: widget.content,
        mode: mode,
        repo: widget.repo,
        onEntry: widget.onEntry,
        onOpen: widget.onOpen,
        onDone: closeSession,
      );
    });
  }

  /// A mock takes the whole window (no sidebar) until it is submitted.
  bool inMock = false;

  void startMock(MockPaper paper) {
    setState(() {
      inMock = true;
      sessionKey = 'mock-${paper.id}-${DateTime.now().microsecondsSinceEpoch}';
      session = CbtScreen(
        paper: paper,
        clock: widget.now == null ? null : () => widget.now!,
        onSubmit: (a, started) async {
          final r = a.score();
          await widget.repo?.saveMock(paper, r, started: started);
          showResult(paper, r);
        },
      );
    });
  }

  void showResult(MockPaper paper, MockResult r) {
    setState(() {
      inMock = false;
      sessionKey = 'result-${paper.id}-${DateTime.now().microsecondsSinceEpoch}';
      session = MockResultScreen(paper: paper, result: r, onDone: closeSession);
    });
  }

  void closeSession() {
    inMock = false;
    setState(() => session = null);
    _refresh();
  }

  Future<void> _startRevision() async {
    final qs = await widget.repo?.dueForRevision() ?? const <Question>[];
    if (qs.isNotEmpty) startSession('Revision', qs, 'practice');
  }

  Future<void> _startUnit(Unit u) async {
    final done = await widget.repo?.attemptedIds() ?? const <String>{};
    final qs = widget.content.forUnit(u.id);
    final fresh = qs.where((q) => !done.contains(q.id)).toList();
    startSession(u.name, fresh.isEmpty ? qs : fresh, 'practice');
  }

  Widget _body() {
    if (designSheet) return const DesignSheet();
    if (session != null && (inMock || sessionKey!.startsWith('result-'))) return KeyedSubtree(key: ValueKey(sessionKey), child: session!);
    if (session != null) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
          child: Keycap(key: const ValueKey('close-session'), icon: Icons.arrow_back_rounded, label: 'Back', size: Keycaps.s,
              tone: KeycapTone.ghost, onPressed: closeSession),
        ),
        Expanded(child: KeyedSubtree(key: ValueKey(sessionKey), child: session!)),
      ]);
    }
    final now = widget.now ?? DateTime.now();
    final p = ProgressSnapshot(
      streak: progress.streak, solvedToday: progress.solvedToday, solvedTotal: progress.solvedTotal,
      dailyGoal: dailyGoal, lastUnitId: progress.lastUnitId, leftInLastUnit: progress.leftInLastUnit,
      revisionDue: progress.revisionDue);
    return switch (section) {
      Section.today => TodayScreen(
          content: widget.content,
          progress: p,
          now: now,
          onStartSet: () => startSession('Daily practice set', widget.content.dailySet(now), 'daily'),
          onStartDiagnostic: () => startSession('Diagnostic', widget.content.diagnostic(), 'diagnostic'),
          onContinue: p.lastUnitId == null ? null : () => _startUnit(widget.content.unitById[p.lastUnitId]!),
          onRevise: _startRevision,
        ),
      Section.chapters => ChaptersScreen(content: widget.content, repo: widget.repo, onOpen: _startUnit),
      Section.formulas => FormulaSheetsScreen(key: ValueKey('formulas-$formulaUnit'), content: widget.content, initialUnit: formulaUnit),
      Section.practice => PracticeScreen(content: widget.content, repo: widget.repo, onStart: (t, qs) => startSession(t, qs, 'practice')),
      Section.tests => TestsScreen(
          library: mocks,
          repo: widget.repo,
          onStart: startMock,
          onOpenResult: (paper, rec) => showResult(paper, MockResult.fromDetail(paper, rec.detail)),
        ),
      Section.bookmarks => BookmarksScreen(content: widget.content, repo: widget.repo, onStart: (t, qs) => startSession(t, qs, 'practice')),
      Section.stats => StatsScreen(content: widget.content, repo: widget.repo, now: now, onStartSet: (t, qs) => startSession(t, qs, 'practice')),
      Section.settings => SettingsScreen(
          appearance: widget.appearance,
          onAppearance: widget.onAppearance,
          dailyGoal: dailyGoal,
          onDailyGoal: (g) {
            setState(() => dailyGoal = g);
            widget.repo?.setDailyGoal(g);
          },
          onOpenDesignSheet: () => setState(() => designSheet = true),
          reminderMinute: reminderMinute,
          diagnostics: [
            ('Content pack', '${widget.content.questions.length} questions · ${widget.content.units.length} chapters · ${mocks.papers.length} mock tests'),
            ('Progress', widget.repo == null ? 'Not saved (preview)' : 'Saved on this device'),
            ('Study reminder', reminderMinute == null ? 'Off' : 'On, ${SettingsScreen.clockText(reminderMinute!)}'),
            ('Version', '$appVersion · ${Platform.isAndroid ? 'Android' : 'macOS'} ${Platform.operatingSystemVersion}'),
          ],
          onReminderMinute: (m) {
            setState(() => reminderMinute = m);
            widget.repo?.db.setSetting('reminderTime', m == null ? '' : '$m');
          },
        ),
    };
  }

  void _go(Section s) {
    setState(() {
      inMock = false;
      section = s;
      if (s != Section.formulas) formulaUnit = null;
      designSheet = false;
      session = null;
    });
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    return LayoutBuilder(builder: (context, box) {
      final wide = box.maxWidth >= 720;
      if (inMock) return Paper(child: _body());
      final body = Paper(child: KeyedSubtree(key: ValueKey(designSheet ? 'sheet' : (session != null ? sessionKey : section.name)), child: _body()));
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

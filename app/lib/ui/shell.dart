import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' show Icons, showDialog;
import 'package:flutter/widgets.dart';

import '../practice/content.dart';
import '../practice/repo.dart';
import '../vault/entry_gate.dart';
import '../design/tokens.g.dart';
import '../practice/progress.dart';
import '../practice/desk_card.dart';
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
import 'widgets/page_turn.dart';
import 'widgets/paper.dart';
import 'widgets/book.dart';
import 'widgets/today_entry.dart';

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
      this.now, this.initial = Section.today, this.progress = ProgressSnapshot.fresh, this.repo, this.onEntry, this.onOpen, this.routes, this.onCheckUpdates});
  final Content content;
  final PracticeRepo? repo;
  final Future<EntryOutcome> Function(String typed, {bool reset})? onEntry;
  final void Function(EntryOutcome outcome)? onOpen;
  final ValueListenable<String?>? routes;
  final Future<String> Function()? onCheckUpdates;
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
  bool _entryPromptOpen = false;

  bool get _android => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  VoidCallback? get _todayHold => _android && widget.onEntry != null && widget.onOpen != null ? _promptForEntry : null;

  Future<void> _promptForEntry() async {
    if (_entryPromptOpen) return;
    final verify = widget.onEntry;
    if (verify == null) return;
    _entryPromptOpen = true;
    try {
      final outcome = await showDialog<EntryOutcome>(
        context: context,
        barrierDismissible: false,
        builder: (_) => TodayEntryPrompt(verify: verify),
      );
      if (mounted && outcome != null) widget.onOpen?.call(outcome);
    } finally {
      _entryPromptOpen = false;
    }
  }

  /// The question run in progress, shown in place of the section until it is closed.
  Widget? session;
  String? sessionKey;

  @override
  void initState() {
    super.initState();
    _refresh();
    _loadReminder();
    _loadDeskCard();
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
  int? reminderMinute; // off until turned on in Settings

  /// Mac desk card: on, and the exam day it counts down to.
  (bool, DateTime)? deskCard;

  Future<void> _loadDeskCard() async {
    final db = widget.repo?.db;
    if (db == null || !(Platform.isMacOS || Platform.isAndroid)) return;
    final on = await db.setting(DeskSettings.on) != 'off';
    final exam = DeskSettings.examFrom(await db.setting(DeskSettings.exam));
    if (mounted) setState(() => deskCard = (on, exam));
  }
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
      revisionDue: progress.revisionDue, weekAnswered: progress.weekAnswered, weekCorrect: progress.weekCorrect,
      weakUnitId: progress.weakUnitId, weakRight: progress.weakRight, weakTried: progress.weakTried);
    return switch (section) {
      Section.today => TodayScreen(
          content: widget.content,
          progress: p,
          now: now,
          onTitleHold: _todayHold,
          onStartSet: () => startSession('Daily practice set', widget.content.dailySet(now), 'daily'),
          onStartDiagnostic: () => startSession('Diagnostic', widget.content.diagnostic(), 'diagnostic'),
          onContinue: p.lastUnitId == null ? null : () => _startUnit(widget.content.unitById[p.lastUnitId]!),
          onRevise: _startRevision,
          onWeakSpot: p.weakUnitId == null ? null : () async {
            final u = widget.content.unitById[p.weakUnitId]!;
            final qs = await widget.repo?.fixSet(u.id) ?? widget.content.forUnit(u.id);
            startSession(u.name, qs, 'practice');
          },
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
          onCheckUpdates: widget.onCheckUpdates,
          reminderMinute: reminderMinute,
          diagnostics: [
            ('Content pack', '${widget.content.questions.length} questions · ${widget.content.units.length} chapters · ${mocks.papers.length} mock tests'),
            ('Progress', widget.repo == null ? 'Not saved (preview)' : 'Saved on this device'),
            ('Study reminder', reminderMinute == null ? 'Off' : 'On, ${SettingsScreen.clockText(reminderMinute!)}'),
            ('Version', '$appVersion · ${Platform.isAndroid ? 'Android' : 'macOS'} ${Platform.operatingSystemVersion}'),
          ],
          deskCard: deskCard,
          onDeskCard: (v) async {
            setState(() => deskCard = v);
            final db = widget.repo?.db;
            if (db == null) return;
            await db.setSetting(DeskSettings.on, v.$1 ? 'on' : 'off');
            await db.setSetting(DeskSettings.exam, DeskSettings.examText(v.$2));
            deskCardPoke.value++;
          },
          onReminderMinute: (m) {
            setState(() => reminderMinute = m);
            widget.repo?.db.setSetting('reminderTime', m == null ? '' : '$m');
          },
        ),
    };
  }

  String get _footer => '${widget.content.questions.length} questions · ${mocks.papers.length} mocks';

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
    return LayoutBuilder(builder: (context, box) {
      final wide = box.maxWidth >= 720;
      Widget page(Widget child) => Paper(
        laid: true,
        gutter: wide && !inMock,
        child: _android ? SafeArea(bottom: false, child: child) : child,
      );
      if (inMock) return page(_body());
      final pageKey = designSheet ? 'sheet' : (session != null ? sessionKey! : section.name);
      final body = page(PageTurn(
        pageKey: pageKey,
        // Opening a set or a sheet lays a new leaf on top; changing section turns sideways, in the order of the contents.
        depth: session != null ? 1 : 0,
        order: Section.values.indexOf(section),
        child: KeyedSubtree(key: ValueKey(pageKey), child: _body()),
      ));
      if (wide) {
        return Stack(children: [
          Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(width: 240, child: _Sidebar(current: designSheet ? null : section, onSelect: _go, footer: _footer)),
            Expanded(child: body),
          ]),
          // The silk marker lies along the fore-edge of the cover, over the gutter.
          const Positioned(left: 236, top: -6, child: IgnorePointer(child: Ribbon(width: 18, length: 380))),
        ]);
      }
      return Column(children: [
        Expanded(child: body),
        _BottomTabs(current: section, onSelect: _go, onTodayHold: _todayHold),
      ]);
    });
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.current, required this.onSelect, required this.footer});
  final Section? current;
  final ValueChanged<Section> onSelect;
  final String footer;
  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    final t = rw.type;
    Widget item(Section s, int n) {
      final active = s == current;
      final number = n.toString().padLeft(2, '0');
      return Semantics(
        selected: active,
        button: true,
        child: GestureDetector(
          key: ValueKey('nav-${s.name}'),
          behavior: HitTestBehavior.opaque,
          onTap: () => onSelect(s),
          child: Stack(clipBehavior: Clip.none, children: [
            // A shallow recess pressed into the cloth, and a gold tab at the fore-edge. Both ease in and out, so the
            // mark moves from one entry to the next instead of jumping.
            Positioned.fill(
              top: 2,
              bottom: 2,
              child: AnimatedOpacity(
                opacity: active ? 1 : 0,
                duration: _navFade,
                curve: Curves.easeOutCubic,
                child: DecoratedBox(decoration: BoxDecoration(
                  color: const Color(0x1F000000),
                  borderRadius: BorderRadius.circular(3),
                  boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 3, spreadRadius: -1, offset: Offset(0, 1))],
                )),
              ),
            ),
            Positioned(
              left: -16,
              top: 8,
              bottom: 8,
              child: AnimatedSlide(
                offset: active ? Offset.zero : const Offset(-1, 0),
                duration: _navFade,
                curve: Curves.easeOutCubic,
                child: AnimatedOpacity(
                  opacity: active ? 1 : 0,
                  duration: _navFade,
                  child: Container(width: 4, decoration: BoxDecoration(
                    color: rw.p.foil, borderRadius: const BorderRadius.horizontal(right: Radius.circular(2)))),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
              child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                SizedBox(width: 26, child: _Ink(active: active, child: active ? FoilText(number, style: t.label) : DebossText(number, style: t.label))),
                Flexible(
                  child: _Ink(
                    active: active,
                    child: active
                        ? FoilText(sectionLabels[s]!, style: t.title2.copyWith(fontSize: 18))
                        : DebossText(sectionLabels[s]!, style: t.title2.copyWith(fontSize: 17)),
                  ),
                ),
              ]),
            ),
          ]),
        ),
      );
    }

    final sections = Section.values.where((s) => s != Section.settings).toList();
    return ClothPanel(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 32, 20, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 0, 28),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              FoilText('Rankwise', style: t.display.copyWith(fontSize: 32, height: 1)),
              const SizedBox(height: 10),
              Container(height: 1, decoration: BoxDecoration(gradient: LinearGradient(colors: [rw.p.foil, rw.p.foilLo, rw.p.foilLo.withValues(alpha: 0)]))),
              const SizedBox(height: 8),
              FoilText('practice book · jee & bitsat', style: t.label.copyWith(fontSize: 12)),
            ]),
          ),
          for (var i = 0; i < sections.length; i++) item(sections[i], i + 1),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 0, 8),
            child: DebossText(footer.toLowerCase(), style: t.label.copyWith(fontSize: 12)),
          ),
          item(Section.settings, sections.length + 1),
        ]),
      ),
    );
  }
}

class _BottomTabs extends StatelessWidget {
  const _BottomTabs({required this.current, required this.onSelect, this.onTodayHold});
  final Section current;
  final ValueChanged<Section> onSelect;
  final VoidCallback? onTodayHold;
  static const tabs = [Section.today, Section.chapters, Section.practice, Section.tests, Section.stats, Section.settings];
  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    return ClothPanel(
      spine: false,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 64,
          child: Row(children: [
            for (final s in tabs)
              Expanded(
                child: TodayHold(
                  onHold: s == Section.today ? onTodayHold : null,
                  child: GestureDetector(
                    key: ValueKey('tab-${s.name}'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onSelect(s),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      // The chosen tab's icon turns to foil and rises a hair; the label inks over.
                      TweenAnimationBuilder<double>(
                        tween: Tween(end: s == current ? 1 : 0),
                        duration: _navFade,
                        curve: Curves.easeOutCubic,
                        builder: (context, v, _) => Transform.translate(
                          // Rises a hair mid-change and settles back where it was.
                          offset: Offset(0, context.rw.access.reduceMotion || v == 0 || v == 1 ? 0 : -3 * (1 - (2 * v - 1).abs())),
                          child: Icon(sectionIcons[s], size: 21, color: Color.lerp(rw.p.clothInk, rw.p.foil, v),
                              shadows: const [Shadow(color: Color(0x73000000), offset: Offset(0, -1))]),
                        ),
                      ),
                      const SizedBox(height: 4),
                      // Scales down rather than touching the screen edge on narrow phones.
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: _Ink(
                          active: s == current,
                          child: s == current
                              ? FoilText(sectionLabels[s]!, style: rw.type.caption.copyWith(fontFamily: RwFonts.display, fontSize: 12))
                              : DebossText(sectionLabels[s]!, style: rw.type.caption.copyWith(fontFamily: RwFonts.display, fontSize: 12)),
                        ),
                      ),
                    ]),
                  ),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

const _navFade = Duration(milliseconds: 200);

/// Crossfades a label between its debossed and foiled look when its entry is chosen.
class _Ink extends StatelessWidget {
  const _Ink({required this.active, required this.child});
  final bool active;
  final Widget child;
  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
        duration: _navFade,
        layoutBuilder: (cur, prev) => Stack(fit: StackFit.passthrough, alignment: Alignment.centerLeft, children: [...prev, ?cur]),
        child: KeyedSubtree(key: ValueKey(active), child: child),
      );
}

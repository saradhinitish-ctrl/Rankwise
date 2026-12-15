import 'dart:typed_data';
import 'dart:io';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'dart:math' as math;
import 'package:rankwise/margin/shared_desk.dart';
import 'package:rankwise/margin/thread.dart';
import 'package:rankwise/ui/margin/desk_art.dart' show DeskBoard;
import 'package:rankwise/ui/margin/shared_desk_view.dart';
import 'package:rankwise/ui/margin/thread_view.dart';
import 'package:rankwise/ui/margin/desk_host.dart';
import 'package:rankwise/margin/desk_session.dart';
import 'package:rankwise/practice/mock.dart';
import 'package:rankwise/practice/db.dart';
import 'package:rankwise/practice/repo.dart';
import 'package:rankwise/practice/check.dart';
import 'package:rankwise/ui/app.dart';
import 'package:rankwise/ui/screens/design_sheet.dart';
import 'package:rankwise/ui/shell.dart';
import 'package:rankwise/ui/theme.dart';
import 'package:rankwise/ui/widgets/paper.dart';

import 'support/ui_harness.dart';
import 'package:rankwise/health/health.dart';
import 'package:rankwise/health/report.dart' show label;

/// Snapshot tests (5.12 item 13): the design sheet and the main Practice screens in Day and Night.
/// The PNGs are copied to docs/review/ by tools/export_review.sh. Regenerate deliberately with --update-goldens.
void main() {
  setUpAll(loadAppFonts);
  final now = DateTime(2026, 12, 13, 9, 30);

  Future<void> mount(WidgetTester tester, Size size, Widget app) async {
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await loadGrain(tester);
    await tester.pumpWidget(SizedBox.expand(key: const ValueKey('shot'), child: app));
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> shot(WidgetTester tester, Size size, Widget app, String name, {double topInset = 0}) async {
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2;
    tester.view.padding = FakeViewPadding(top: topInset * 2);
    addTearDown(tester.view.reset);
    await loadGrain(tester);
    await tester.pumpWidget(SizedBox.expand(key: const ValueKey('shot'), child: app));
    await tester.pump(const Duration(seconds: 1));
    await expectLater(find.byKey(const ValueKey('shot')), matchesGoldenFile('goldens/$name.png'));
  }

  for (final night in [false, true]) {
    final mode = night ? 'night' : 'day';

    testWidgets('design sheet $mode', (tester) async {
      await shot(
        tester,
        const Size(1440, 2440),
        Directionality(
          textDirection: TextDirection.ltr,
          child: RwScope(night: night, child: const Paper(child: DesignSheet(animate: false, scrollable: false))),
        ),
        'design_sheet_$mode',
      );
    });

    testWidgets('today $mode', (tester) async {
      await shot(tester, const Size(1280, 860),
          RankwiseApp(content: loadContent(), appearance: night ? Appearance.night : Appearance.day, now: now), 'today_$mode');
    });
  }

  testWidgets('today android day', (tester) async {
    await shot(tester, const Size(412, 915), RankwiseApp(content: loadContent(), appearance: Appearance.day, now: now), 'today_android_day',
        topInset: 28);
  });

  testWidgets('question day', (tester) async {
    final c = loadContent();
    final q = c.questions.firstWhere((q) => q.id == 'phy-rotational-motion-03');
    await mount(tester, const Size(1280, 860), RankwiseApp(content: c, appearance: Appearance.day, now: now));
    // The question itself, mid-answer, inside the shell.
    final shell = tester.state<PracticeShellState>(find.byType(PracticeShell));
    shell.startSession('Rotational Motion', [q, ...c.forUnit(q.unit).where((x) => x.id != q.id)], 'practice');
    await tester.pump(); // the new page starts settling in (PageTurn); the next pump lets it finish
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.byKey(const ValueKey('option-1')));
    await tester.pump(const Duration(milliseconds: 300));
    await expectLater(find.byKey(const ValueKey('shot')), matchesGoldenFile('goldens/question_day.png'));
  });

  testWidgets('numerical question night, answered wrong with the solution open', (tester) async {
    final c = loadContent();
    final q = c.questions.firstWhere((q) => q.id == 'phy-thermodynamics-03');
    await mount(tester, const Size(1280, 860), RankwiseApp(content: c, appearance: Appearance.night, now: now));
    tester.state<PracticeShellState>(find.byType(PracticeShell)).startSession('Thermodynamics', [q], 'practice');
    await tester.pump(); // the new page starts settling in (PageTurn); the next pump lets it finish
    await tester.pump(const Duration(milliseconds: 600));
    await tester.enterText(find.byKey(const ValueKey('answer-field')), '1500');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('check')));
    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.byKey(const ValueKey('solution')));
    await tester.pump(const Duration(milliseconds: 600));
    await expectLater(find.byKey(const ValueKey('shot')), matchesGoldenFile('goldens/question_night.png'));
  });

  testWidgets('chapters day', (tester) async {
    await shot(tester, const Size(1280, 860),
        RankwiseApp(content: loadContent(), appearance: Appearance.day, now: now, initial: Section.chapters), 'chapters_day');
  });

  testWidgets('formula sheets night', (tester) async {
    await shot(tester, const Size(1280, 860),
        RankwiseApp(content: loadContent(), appearance: Appearance.night, now: now, initial: Section.formulas), 'formulas_night');
  });

  testWidgets('tests day', (tester) async {
    await shot(tester, const Size(1280, 860),
        RankwiseApp(content: loadContent(), appearance: Appearance.day, now: now, initial: Section.tests), 'tests_day');
  });

  testWidgets('mock CBT day, mid-test', (tester) async {
    final c = loadContent();
    await mount(tester, const Size(1440, 900), RankwiseApp(content: c, appearance: Appearance.day, now: now, initial: Section.tests));
    final shell = tester.state<PracticeShellState>(find.byType(PracticeShell));
    shell.startMock(shell.mocks.papers.first);
    await tester.pump(const Duration(milliseconds: 300));
    // A realistic palette: answered, marked, answered-and-marked, skipped.
    for (var i = 0; i < 7; i++) {
      final q = shell.mocks.papers.first.questions[i];
      if (i != 3 && i != 5) await tester.tap(find.byKey(ValueKey('mock-option-${(q.options!.correct + i) % 4}')));
      await tester.pump();
      await tester.tap(find.byKey(ValueKey(i == 2 || i == 5 ? 'mark-next' : 'save-next')));
      await tester.pump(const Duration(milliseconds: 200));
    }
    await tester.tap(find.byKey(const ValueKey('mock-option-2')));
    await tester.pump(const Duration(milliseconds: 300));
    await expectLater(find.byKey(const ValueKey('shot')), matchesGoldenFile('goldens/mock_cbt_day.png'));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('mock result night', (tester) async {
    final c = loadContent();
    await mount(tester, const Size(1280, 860), RankwiseApp(content: c, appearance: Appearance.night, now: now, initial: Section.tests));
    final shell = tester.state<PracticeShellState>(find.byType(PracticeShell));
    final paper = shell.mocks.papers.first;
    final answers = [
      for (var i = 0; i < paper.questions.length; i++)
        i % 5 == 4 ? null : (paper.questions[i].isNumerical ? formatAnswer(paper.questions[i].answer! * (i % 3 == 0 ? 2 : 1)) : '${(paper.questions[i].options!.correct + (i % 4 == 3 ? 1 : 0)) % 4}')
    ];
    shell.showResult(paper, MockResult.of(paper, answers, [for (var i = 0; i < paper.questions.length; i++) 60000 + (i * 7919) % 120000]));
    await tester.pump(); // the new page starts settling in (PageTurn); the next pump lets it finish
    await tester.pump(const Duration(milliseconds: 600));
    await expectLater(find.byKey(const ValueKey('shot')), matchesGoldenFile('goldens/mock_result_night.png'));
  });

  testWidgets('practice filters day', (tester) async {
    await mount(tester, const Size(1280, 860),
        RankwiseApp(content: loadContent(), appearance: Appearance.day, now: now, initial: Section.practice));
    await tester.tap(find.byKey(const ValueKey('f-subject-physics')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('f-kind-num')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await expectLater(find.byKey(const ValueKey('shot')), matchesGoldenFile('goldens/practice_day.png'));
  });

  /// Seeds ten weeks of believable practice through the real repo (attempts only, as a student would make them).
  Future<PracticeRepo> seeded(WidgetTester tester) async {
    final c = loadContent();
    late PracticeRepo repo;
    await tester.runAsync(() async {
      var clock = now;
      repo = PracticeRepo(PracticeDb.memory(), c, clock: () => clock);
      var k = 0;
      for (var d = 70; d >= 1; d--) {
        if (d % 7 == 3 || d % 11 == 0) continue;
        clock = now.subtract(Duration(days: d));
        final n = 3 + (d * 7) % 12;
        for (var i = 0; i < n; i++) {
          final q = c.questions[(k * 37) % c.questions.length];
          k++;
          final weak = q.unit == 'phy-rotational-motion' || q.unit == 'chem-coordination';
          await repo.record(q, correct: weak ? i % 4 == 0 : (k % 4 != 0), timeMs: 40000 + (k * 1931) % 90000, mode: 'practice');
        }
      }
      for (final q in c.forUnit('phy-rotational-motion').take(6)) {
        await repo.record(q, correct: false, timeMs: 150000, mode: 'practice');
      }
      await repo.setBookmark(c.forUnit('phy-optics')[1].id, true);
      await repo.setBookmark(c.forUnit('math-integral-calculus')[0].id, true);
      await repo.setBookmark(c.forUnit('chem-equilibrium')[2].id, true);
    });
    return repo;
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('stats night', (tester) async {
    final repo = await seeded(tester);
    await mount(tester, const Size(1280, 1100),
        RankwiseApp(content: loadContent(), repo: repo, appearance: Appearance.night, now: now, initial: Section.stats));
    await settle(tester);
    await expectLater(find.byKey(const ValueKey('shot')), matchesGoldenFile('goldens/stats_night.png'));
  });

  testWidgets('bookmarks day', (tester) async {
    final repo = await seeded(tester);
    await mount(tester, const Size(1280, 860),
        RankwiseApp(content: loadContent(), repo: repo, appearance: Appearance.day, now: now, initial: Section.bookmarks));
    await settle(tester);
    await expectLater(find.byKey(const ValueKey('shot')), matchesGoldenFile('goldens/bookmarks_day.png'));
  });

  /// A believable evening: two days, groups, a reply, reactions, formatting, a big emoji, one unsent, every tick state.
  Future<(Thread, Thread)> conversation(WidgetTester tester) async {
    final (la, lb) = LoopLink.pair();
    var t = DateTime(2026, 12, 12, 22, 40);
    final me = Thread(link: la, clock: () => t, deviceId: 'me');
    final them = Thread(link: lb, clock: () => t, deviceId: 'them');
    Future<void> at(int dayOffset, int h, int m) async {
      t = DateTime(2026, 12, 12 + dayOffset, h, m);
      await tester.pump();
    }

    await at(0, 22, 40);
    them.send('did you finish the *rotational motion* set?');
    await at(0, 22, 41);
    me.send('almost, stuck on the rolling disc one');
    await at(0, 22, 41);
    me.send('the one where it rolls without slipping 😭');
    await at(0, 22, 44);
    them.send('use _energy_, not torque. KE = ½Iω² + ½mv²');
    await at(0, 22, 46);
    me.send('ohhh that works');
    await at(0, 22, 46);
    them.react(them.lines.last.id, '😂');
    await at(1, 20, 2);
    them.send('good morning nerd ☀️');
    await at(1, 20, 3);
    them.send('mock 2 tonight? www.nta.ac.in has the new pattern');
    final ask = them.lines.last;
    await at(1, 20, 15);
    me.send('yes!! after dinner', replyTo: me.byId(ask.id)!.id);
    await at(1, 20, 15);
    me.send('🥳');
    await at(1, 20, 18);
    them.send('wrong chat lol');
    await at(1, 20, 18);
    them.unsend(them.lines.last.id);
    await at(1, 20, 21);
    me.send('`v = ωr` is all you need');
    await at(1, 20, 21);
    final seenUpTo = me.lines.where((l) => !l.mine).last.id;
    me.seen(seenUpTo);
    them.seen(them.lines.where((l) => !l.mine).toList()[them.lines.where((l) => !l.mine).length - 2].id);
    await tester.pump(const Duration(seconds: 2));
    la.peerUp = false;
    await at(1, 20, 23);
    me.send('ok see you at 9');
    await tester.pump();
    la.up = false;
    me.online = false;
    me.send('bring snacks');
    await tester.pump();
    return (me, them);
  }

  for (final (night, size, name) in [(false, const Size(1100, 760), 'thread_day'), (true, const Size(1100, 760), 'thread_night'), (false, const Size(412, 915), 'thread_android_day')]) {
    testWidgets(name, (tester) async {
      final (me, them) = await conversation(tester);
      await shot(
        tester,
        size,
        MaterialApp(
          debugShowCheckedModeBanner: false,
          builder: (context, c) => RwScope(night: night, child: c!),
          home: ThreadView(thread: me, name: 'Doubt notes', subtitle: ValueNotifier('online'), theirTyping: ValueNotifier(true), clock: () => DateTime(2026, 12, 13, 20, 24)),
        ),
        name,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(minutes: 1));
      me.dispose();
      them.dispose();
    });
  }

  // Pairing screens (10.1), offline: the session is put at each step by hand.
  for (final (step, name) in [(DeskStep.welcome, 'pair_welcome'), (DeskStep.safety, 'pair_safety'), (DeskStep.consent, 'pair_consent')]) {
    testWidgets(name, (tester) async {
      final s = DeskSession(dir: Directory.systemTemp, key: Uint8List(32), config: null)
        ..step = step
        ..safety = (emojis: ['🦊', '🌵', '⚓', '🎈'], digits: '402915738264');
      await shot(
        tester,
        const Size(412, 915),
        MaterialApp(
          debugShowCheckedModeBanner: false,
          builder: (context, c) => RwScope(night: false, child: c!),
          home: DeskHost(session: s, onLock: () {}),
        ),
        name,
      );
      await tester.pumpWidget(const SizedBox());
      s.dispose();
    });
  }

  // Health (24.2): four devices, one amber and one red problem, the delivery cell opened.
  testWidgets('health_page', (tester) async {
    final at = DateTime(2026, 12, 13, 21, 12);
    Health dev(String id, String platform) => Health(deviceId: id, platform: platform, version: '1.4.2', clock: () => at);
    final mac = dev('a', 'macos'), phone = dev('b', 'android'), herMac = dev('c', 'macos'), herPhone = dev('d', 'android');
    for (final h in [mac, phone, herMac, herPhone]) {
      for (final p in [Part.firebase, Part.delivery, Part.decryption, Part.order, Part.notices, Part.history, Part.database, Part.performance]) {
        h.ok(p);
      }
    }
    herPhone.report(HCode.ntf008);
    herPhone.report(HCode.dlv002, level: Level.amber, ctx: {'lagMs': 21000});
    phone.report(HCode.prf017, ctx: {'ms': 2300});
    final s = DeskSession(dir: Directory.systemTemp, key: Uint8List(32), config: null, health: mac);
    final ds = label([(d: mac.snapshot(), mine: true), (d: phone.snapshot(), mine: true), (d: herMac.snapshot(), mine: false), (d: herPhone.snapshot(), mine: false)]);
    await mount(tester, const Size(900, 1100), MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: (context, c) => RwScope(night: false, child: c!),
      home: DeskHost(session: s, onLock: () {}),
    ));
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav.push(PageRouteBuilder<void>(opaque: false, pageBuilder: (c, a, b) => HealthPage(session: s, devices: () => ds, now: () => at)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('cell-notices-3')));
    await tester.pumpAndSettle();
    await expectLater(find.byKey(const ValueKey('shot')), matchesGoldenFile('goldens/health_page.png'));
    s.dispose();
  });

  // Phones (Kira's ask): every Practice screen at a real Android size, so the phone layout is reviewed on its own.
  const phone = Size(412, 915);
  for (final (section, night, name) in [
    (Section.chapters, false, 'phone_chapters_day'), (Section.formulas, true, 'phone_formulas_night'),
    (Section.tests, false, 'phone_tests_day'), (Section.practice, false, 'phone_practice_day'),
    (Section.settings, false, 'phone_settings_day'),
  ]) {
    testWidgets(name, (tester) async {
      await shot(tester, phone, RankwiseApp(content: loadContent(), appearance: night ? Appearance.night : Appearance.day, now: now, initial: section), name);
    });
  }

  testWidgets('phone_today_night', (tester) async {
    await shot(tester, phone, RankwiseApp(content: loadContent(), appearance: Appearance.night, now: now), 'phone_today_night',
        topInset: 28);
  });

  testWidgets('phone_question_day', (tester) async {
    final c = loadContent();
    final q = c.questions.firstWhere((q) => q.id == 'phy-rotational-motion-03');
    await mount(tester, phone, RankwiseApp(content: c, appearance: Appearance.day, now: now));
    tester.state<PracticeShellState>(find.byType(PracticeShell)).startSession('Rotational Motion', [q, ...c.forUnit(q.unit).where((x) => x.id != q.id)], 'practice');
    await tester.pump(); // the new page starts settling in (PageTurn); the next pump lets it finish
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.byKey(const ValueKey('option-1')));
    await tester.pump(const Duration(milliseconds: 300));
    await expectLater(find.byKey(const ValueKey('shot')), matchesGoldenFile('goldens/phone_question_day.png'));
  });

  testWidgets('phone_question_night (numerical, wrong, solution open)', (tester) async {
    final c = loadContent();
    final q = c.questions.firstWhere((q) => q.id == 'phy-thermodynamics-03');
    await mount(tester, phone, RankwiseApp(content: c, appearance: Appearance.night, now: now));
    tester.state<PracticeShellState>(find.byType(PracticeShell)).startSession('Thermodynamics', [q], 'practice');
    await tester.pump(); // the new page starts settling in (PageTurn); the next pump lets it finish
    await tester.pump(const Duration(milliseconds: 600));
    await tester.enterText(find.byKey(const ValueKey('answer-field')), '1500');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('check')));
    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.ensureVisible(find.byKey(const ValueKey('solution')));
    await tester.tap(find.byKey(const ValueKey('solution')));
    await tester.pump(const Duration(milliseconds: 600));
    await expectLater(find.byKey(const ValueKey('shot')), matchesGoldenFile('goldens/phone_question_night.png'));
  });

  testWidgets('phone_mock_cbt_day', (tester) async {
    final c = loadContent();
    await mount(tester, phone, RankwiseApp(content: c, appearance: Appearance.day, now: now, initial: Section.tests));
    final shell = tester.state<PracticeShellState>(find.byType(PracticeShell));
    shell.startMock(shell.mocks.papers.first);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const ValueKey('mock-option-1')));
    await tester.pump(const Duration(milliseconds: 300));
    await expectLater(find.byKey(const ValueKey('shot')), matchesGoldenFile('goldens/phone_mock_cbt_day.png'));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('phone_mock_result_day', (tester) async {
    final c = loadContent();
    await mount(tester, phone, RankwiseApp(content: c, appearance: Appearance.day, now: now, initial: Section.tests));
    final shell = tester.state<PracticeShellState>(find.byType(PracticeShell));
    final paper = shell.mocks.papers.first;
    final answers = [for (var i = 0; i < paper.questions.length; i++) i % 5 == 4 ? null : (paper.questions[i].isNumerical ? formatAnswer(paper.questions[i].answer!) : '${paper.questions[i].options!.correct}')];
    shell.showResult(paper, MockResult.of(paper, answers, [for (var i = 0; i < paper.questions.length; i++) 90000]));
    await tester.pump(); // the new page starts settling in (PageTurn); the next pump lets it finish
    await tester.pump(const Duration(milliseconds: 600));
    await expectLater(find.byKey(const ValueKey('shot')), matchesGoldenFile('goldens/phone_mock_result_day.png'));
  });

  testWidgets('phone_stats_day', (tester) async {
    final repo = await seeded(tester);
    await mount(tester, phone, RankwiseApp(content: loadContent(), repo: repo, appearance: Appearance.day, now: now, initial: Section.stats));
    await settle(tester);
    await expectLater(find.byKey(const ValueKey('shot')), matchesGoldenFile('goldens/phone_stats_day.png'));
  });

  testWidgets('phone_bookmarks_day', (tester) async {
    final repo = await seeded(tester);
    await mount(tester, phone, RankwiseApp(content: loadContent(), repo: repo, appearance: Appearance.day, now: now, initial: Section.bookmarks));
    await settle(tester);
    await expectLater(find.byKey(const ValueKey('shot')), matchesGoldenFile('goldens/phone_bookmarks_day.png'));
  });

  // Shared desk: rough work, study music and targets, and the doodle sheet.
  SharedDesk sampleDesk() {
    var t = DateTime(2026, 12, 15, 20);
    final d = SharedDesk(deviceId: 'me', send: (_) {}, clock: () => t = t.add(const Duration(seconds: 1)));
    List<Offset> heart(double cx, double cy, double r) => [
          for (var i = 0; i <= 60; i++)
            () {
              final a = i / 60 * 2 * math.pi;
              final x = 16 * math.pow(math.sin(a), 3);
              final y = 13 * math.cos(a) - 5 * math.cos(2 * a) - 2 * math.cos(3 * a) - math.cos(4 * a);
              return Offset(cx + x * r, cy - y * r);
            }()
        ];
    d.addStroke(heart(0.5, 0.42, 0.012), color: 1, width: 5);
    d.addStroke([for (var i = 0; i <= 40; i++) Offset(0.15 + i * 0.0175, 0.78 + 0.03 * math.sin(i / 3))], color: 2);
    d.addStroke([for (var i = 0; i <= 30; i++) Offset(0.2 + i * 0.01, 0.2 + 0.05 * math.cos(i / 2))], color: 0);
    d.addStroke([for (var i = 0; i <= 10; i++) Offset(0.62 + i * 0.025, 0.16)], color: 4, width: 10);
    d.addTrack('Interstellar main theme', link: 'https://music.example.com/interstellar');
    d.addTrack('Lo-fi beats to revise to');
    d.addTrack('Rain on a tin roof, 3 hours', link: 'https://www.example.com/watch?v=rain');
    final a = d.addTarget('Sunrise at the lake')!;
    d.addTarget('Cook pasta from scratch');
    d.addTarget('Finish the organic chemistry deck together');
    final c = d.addTarget('Night walk after results')!;
    d.tick(a.id, true);
    d.tick(c.id, true);
    return d;
  }

  for (final (tab, night, size, name) in [
    (0, false, const Size(412, 915), 'desk_board_android_day'),
    (1, false, const Size(1100, 760), 'desk_music_day'),
    (2, true, const Size(412, 915), 'desk_targets_android_night'),
  ]) {
    testWidgets(name, (tester) async {
      final d = sampleDesk();
      await shot(
        tester,
        size,
        MaterialApp(
          debugShowCheckedModeBanner: false,
          builder: (context, c) => RwScope(night: night, child: c!),
          home: Stack(children: [const Positioned.fill(child: DeskBoard()), SharedDeskSheet(desk: d, tab: tab)]),
        ),
        name,
      );
      await tester.pumpWidget(const SizedBox());
      d.dispose();
    });
  }
}

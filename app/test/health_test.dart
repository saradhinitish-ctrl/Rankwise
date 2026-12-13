// Spec 24.8: fault injection triggers every code; the Health page shows the right colour and text for each; the
// exported report validates against shared/health.schema.json (checked by tools/validate_health.py in CI on the
// files this test writes to build/health/) and contains no canary text.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/health/health.dart';
import 'package:rankwise/health/report.dart';
import 'package:rankwise/margin/desk_session.dart';
import 'package:rankwise/ui/margin/desk_art.dart';
import 'package:rankwise/ui/margin/desk_host.dart';
import 'package:rankwise/ui/theme.dart';

const canary = 'ZQX-CANARY-7731';
final t0 = DateTime(2026, 12, 13, 21, 12);

Health fresh({DateTime Function()? clock}) => Health(deviceId: 'dev-a', platform: 'macos', version: '1.4.2', os: '15.2', model: 'Mac', clock: clock ?? () => t0);

Widget host(Widget w) => RwTheme(
      night: false,
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(data: const MediaQueryData(size: Size(900, 1600)), child: Navigator(onGenerateRoute: (_) => PageRouteBuilder<void>(pageBuilder: (c, a, b) => w))),
      ),
    );

Future<void> writeSample(String name, Map<String, Object?> j, String md) async {
  final d = Directory('build/health')..createSync(recursive: true);
  File('${d.path}/$name.json').writeAsStringSync(const JsonEncoder.withIndent('  ').convert(j));
  File('${d.path}/$name.md').writeAsStringSync(md);
}

void main() {
  group('typed event API (24.3)', () {
    test('only codes and known numbers go in; crash text never does', () {
      final h = fresh();
      h.report(HCode.dlv002, ctx: {'lagMs': 7000, canary: 1, 'note': 3});
      expect(h.events.single.ctx, {'lagMs': 7000});
      h.crash(StateError('$canary user typed this'), StackTrace.current);
      final s = jsonEncode(h.toJson());
      expect(s.contains(canary), isFalse);
      expect(s.contains('user typed'), isFalse);
      expect(h.crashes.single.type, 'StateError');
      expect(h.crashes.single.frames, isNotEmpty);
      expect(h.crashes.single.frames.every((f) => f.file.startsWith('package:') || f.file.startsWith('dart:')), isTrue);
    });

    test('repeats within a minute fold into one event with a count', () {
      final h = fresh();
      h.report(HCode.dec003);
      h.report(HCode.dec003);
      expect(h.events, hasLength(1));
      expect(h.events.single.count, 2);
      expect(h.parts[Part.decryption]!.count24h, 2);
    });

    test('rolling 14 days', () {
      var now = t0;
      final h = fresh(clock: () => now);
      h.report(HCode.net001);
      now = now.add(const Duration(days: 15));
      h.report(HCode.dlv002);
      expect(h.events.map((e) => e.code), ['DLV-002']);
    });

    test('a summary for the other devices is about 1 KB and round-trips', () {
      final h = fresh();
      for (final c in HCode.all) {
        h.report(c);
      }
      final wire = jsonEncode(h.snapshot().toWire());
      expect(wire.length, lessThan(1400), reason: '${wire.length} bytes');
      final back = DeviceHealth.fromWire(jsonDecode(wire))!;
      expect(back.parts[Part.delivery]!.level, Level.red);
      expect(back.parts[Part.delivery]!.lastCode, 'DLV-002');
      expect(DeviceHealth.fromWire({'junk': 1}), isNull);
    });

    test('fault injection is off outside debug builds', () {
      final h = fresh();
      Faults.enabled = false;
      Faults.inject(h, 'NET-001');
      Faults.enabled = true;
      expect(h.events, isEmpty);
    });

    test('crashes: 1 in 7 days is amber, 2 is red, and they age out', () {
      var now = t0;
      final h = fresh(clock: () => now);
      h.crash(Exception(), StackTrace.current);
      expect(h.parts[Part.crashes]!.level, Level.amber);
      h.crash(Exception(), StackTrace.current);
      expect(h.parts[Part.crashes]!.level, Level.red);
      now = now.add(const Duration(days: 8));
      expect(h.parts[Part.crashes]!.level, Level.green);
    });

    test('test_PRF016_hitchesTurnAmber', () {
      final h = fresh();
      for (var i = 0; i < 4; i++) {
        h.hitch(const Duration(milliseconds: 40));
      }
      expect(h.parts[Part.performance], isNull);
      h.hitch(const Duration(milliseconds: 40));
      expect(h.parts[Part.performance]!.level, Level.amber);
    });

    test('test_PRF017_slowOpenReported', () {
      final h = fresh();
      h.opened(const Duration(milliseconds: 800));
      expect(h.parts[Part.performance], isNull);
      h.opened(const Duration(milliseconds: 2400));
      expect(h.parts[Part.performance]!.lastCode, 'PRF-017');
      expect(h.events.single.ctx['ms'], 2400);
    });

    test('test_DB015_corruptFileIsReported', () {
      final h = fresh();
      h.load('{"events": "not a list"}');
      expect(h.parts[Part.database]!.lastCode, 'DB-015');
      expect(h.parts[Part.database]!.level, Level.red);
    });

    test('saved log loads back', () {
      final h = fresh();
      h.report(HCode.his011);
      h.crash(Exception(), StackTrace.current);
      final h2 = fresh()..load(jsonEncode(h.toJson()));
      expect(h2.events.map((e) => e.code), containsAll(['HIS-011', 'CRS-018']));
      expect(h2.crashes, hasLength(1));
      expect(h2.parts[Part.history]!.level, Level.amber);
    });

    test('verdict line', () {
      final h = fresh();
      expect(verdict(label([(d: h.snapshot(), mine: true)])), 'All good on 1 device');
      h.report(HCode.ntf008);
      final peer = fresh()..deviceId = 'dev-b';
      final ds = label([(d: peer.snapshot(), mine: true), (d: DeviceHealth(deviceId: 'x', platform: 'android', version: '1.4.2', at: t0, parts: h.parts), mine: false)]);
      expect(verdict(ds), 'Their phone: background service stopped since 9:12 pm');
    });

    test('two devices of a kind are told apart', () {
      final a = fresh().snapshot();
      expect(label([(d: a, mine: true), (d: a, mine: true), (d: a, mine: false)]).map((x) => x.label), ['your Mac 1', 'your Mac 2', 'their Mac']);
    });
  });

  group('Health page (24.2, 24.8)', () {
    setUp(() {
      final v = TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
      v.physicalSize = const Size(900, 1600);
      v.devicePixelRatio = 1;
    });
    tearDown(() {
      final v = TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
      v.resetPhysicalSize();
      v.resetDevicePixelRatio();
    });
    for (final c in HCode.all) {
      testWidgets('${c.id} shows ${c.part.label} in the right colour and words', (tester) async {
        final h = fresh();
        final s = DeskSession(dir: Directory.systemTemp, key: Uint8List(32), config: null, health: h);
        Faults.inject(h, c.id);
        final expected = c.part == Part.crashes ? Level.amber : c.level;
        await tester.pumpWidget(host(HealthPage(session: s, now: () => t0, write: (j, m) async => 'x', copy: (m) async {})));
        await tester.pump();
        // Verdict names the problem.
        final verdictText = tester.widget<Text>(find.byKey(const ValueKey('health-verdict'))).data!;
        expect(verdictText, 'Your Mac: ${c.short} since 9:12 pm');
        // The cell: its ink colour and its spoken state.
        final cell = find.byKey(ValueKey('cell-${c.part.name}-0'));
        expect(cell, findsOneWidget);
        final paint = tester.widget<CustomPaint>(find.descendant(of: cell, matching: find.byType(CustomPaint)).first);
        expect((paint.painter as dynamic).color, levelInk(expected, DeskPalette.day));
        expect(find.bySemanticsLabel('${c.part.label} on your Mac: ${levelWord(expected)}'), findsOneWidget);
        // Every other row is still "no report yet".
        for (final p in Part.values.where((p) => p != c.part)) {
          expect(find.bySemanticsLabel('${p.label} on your Mac: no report yet'), findsOneWidget);
        }
        // Detail: since when, count, the code and its plain-English meaning, what to do.
        await tester.tap(cell);
        await tester.pump();
        expect(tester.widget<Text>(find.byKey(const ValueKey('health-status'))).data, '${levelWord(expected)[0].toUpperCase()}${levelWord(expected).substring(1)} since 9:12 pm. 1 in the last 24 h.');
        expect(tester.widget<Text>(find.byKey(const ValueKey('health-code'))).data, '${c.id}: ${c.explain}');
        if (c.todo.isNotEmpty) expect(find.text('What to do: ${c.todo}'), findsOneWidget);
      });
    }

    testWidgets('test_NTF007_permissionOffShowsRed, and green once allowed', (tester) async {
      final h = fresh();
      final s = DeskSession(dir: Directory.systemTemp, key: Uint8List(32), config: null, health: h);
      h.report(HCode.ntf007);
      await tester.pumpWidget(host(HealthPage(session: s, now: () => t0)));
      expect(find.bySemanticsLabel('Notifications on your Mac: not working'), findsOneWidget);
      h.ok(Part.notices);
      await tester.pump();
      expect(find.bySemanticsLabel('Notifications on your Mac: fine'), findsOneWidget);
      expect(tester.widget<Text>(find.byKey(const ValueKey('health-verdict'))).data, 'All good on 1 device');
    });

    testWidgets('export and copy: every code in, valid report out, no canary', (tester) async {
      final h = fresh();
      final s = DeskSession(dir: Directory.systemTemp, key: Uint8List(32), config: null, health: h);
      for (final c in HCode.all) {
        Faults.inject(h, c.id);
      }
      h.report(HCode.dlv002, ctx: {'lagMs': 70000, canary: 5});
      h.crash(ArgumentError(canary), StackTrace.current);
      h.opened(const Duration(milliseconds: 900));
      Map<String, Object?>? json;
      String? md, copied;
      await tester.pumpWidget(host(HealthPage(session: s, now: () => t0, write: (j, m) async {
        json = j;
        md = m;
        return '/tmp/health.json';
      }, copy: (m) async => copied = m)));
      Future<void> settle() async {
        for (var i = 0; i < 20 && (json == null || copied == null); i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
          await tester.pump();
        }
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
      }
      await tester.tap(find.byKey(const ValueKey('health-export')));
      await settle();
      await tester.tap(find.byKey(const ValueKey('health-copy')));
      await settle();
      expect(find.text('Copied. It clears from the clipboard in a minute.'), findsOneWidget);
      expect(json, isNotNull);
      expect(copied, md);
      final text = jsonEncode(json) + md!;
      expect(text.contains(canary), isFalse);
      expect(json!['schema'], 'rankwise.health/1');
      expect(json!['overall'], 'red');
      final dev = (json!['devices'] as List).single as Map;
      expect((dev['subsystems'] as Map).keys, Part.values.map((p) => p.name));
      expect(md, contains('Where to look: ${whereToLook['DLV-002']}'));
      expect(md!.indexOf('**RED**'), lessThan(md!.indexOf('**AMBER**')), reason: 'worst first');
      await writeSample('health-all-codes', json!, md!);
    });
  });

  test('report with devices of both people (their summaries only)', () async {
    final me = fresh()..report(HCode.prf017, ctx: {'ms': 2500});
    final them = (fresh()..deviceId = 'dev-b')..report(HCode.ntf008);
    me.receive(DeviceHealth.fromWire(jsonDecode(jsonEncode(DeviceHealth(deviceId: 'dev-b', platform: 'android', version: '1.4.1', at: t0, parts: them.parts).toWire())))!);
    final ds = label([(d: me.snapshot(), mine: true), (d: me.peers['dev-b']!, mine: false)]);
    final j = reportJson(me: me, devices: ds, pairHash: '0123456789abcdef', now: t0);
    final md = reportMd(j);
    expect((j['devices'] as List).length, 2);
    expect(((j['devices'] as List)[1] as Map)['events'], isEmpty, reason: 'only summaries travel (24.4)');
    expect(md, contains('their phone'));
    await writeSample('health-two-devices', j, md);
  });
}

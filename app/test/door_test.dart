import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:rankwise/ui/panel_mode.dart';
import 'package:rankwise/ui/margin/margin_area.dart';
import 'package:rankwise/ui/margin/study_desk.dart';
import 'package:rankwise/ui/theme.dart';
import 'package:rankwise/vault/door.dart';
import 'package:rankwise/vault/entry_gate.dart';
import 'package:rankwise/vault/local_stores.dart';
import 'package:rankwise/vault/pin_set.dart';
import 'package:rankwise/vault/stores.dart';

import 'support/ui_harness.dart';

class MemSecure implements SecureStore {
  final m = <String, Uint8List>{};
  @override
  Future<void> delete(String key) async => m.remove(key);
  @override
  Future<Uint8List?> read(String key) async => m[key];
  @override
  Future<void> write(String key, List<int> value) async => m[key] = Uint8List.fromList(value);
}

final fastEngine = PinEngine(memoryKiB: 1024, iterations: 1);

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('door'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('before any setup, a value in PIN format opens the first page; nothing else does; no counter', () async {
    final secure = MemSecure();
    final door = await Door.open(supportDir: dir, secure: secure, engine: fastEngine);
    expect((await door.knock('123456')).newPin, '123456');
    expect((await door.knock('12345')).opensRoom, isFalse);
    expect((await door.knock('12.5')).opensRoom, isFalse);
    expect((await door.knock('12345678901')).opensRoom, isFalse);
    for (var i = 0; i < 10; i++) {
      await door.knock('999');
    }
    expect((await door.knock('654321')).newPin, '654321', reason: 'no wrong-PIN limit before anything exists');
  });

  test('after setup: the PIN opens with the same database key; settings file and Keychain both hold the counter', () async {
    final secure = MemSecure();
    final door = await Door.open(supportDir: dir, secure: secure, engine: fastEngine);
    final key = await door.setPins(room: '246810', decoy: '135799', engine: fastEngine);
    expect((await door.knock('111111')).showsCorrect, isFalse);
    final decoy = await door.knock('135799');
    expect(decoy.showsCorrect, isFalse);
    expect(decoy.opensRoom && decoy.decoy && decoy.databaseKey == null, isTrue, reason: 'the decoy opens the study notebook, never the notes');
    final open = await door.knock('246810');
    expect(open.opensRoom, isTrue);
    expect(open.newPin, isNull);
    expect(open.databaseKey, key);
    expect(open.previousWrongAttempts, 1);
    expect(File('${dir.path}/settings.bin').existsSync(), isTrue);

    // A relaunch reads the same PINs from the Keychain.
    final again = await Door.open(supportDir: dir, secure: secure, engine: fastEngine);
    expect((await again.knock('246810')).databaseKey, key);
  });

  test('Shift+Z: after one correct PIN the key is kept for opening without it; off by default; gone after erase', () async {
    final secure = MemSecure();
    final door = await Door.open(supportDir: dir, secure: secure, engine: fastEngine);
    final key = await door.setPins(room: '246810', decoy: '135799', engine: fastEngine);
    expect(await door.quickOpen(), isNull, reason: 'off unless the Mac turns it on');
    await door.knock('246810');
    expect(secure.m.containsKey(Door.quickKeyName), isFalse);

    door.keepQuickKey = true;
    await door.knock('135799'); // the decoy keeps nothing
    expect(secure.m.containsKey(Door.quickKeyName), isFalse);
    await door.knock('246810');
    final q = await door.quickOpen();
    expect(q!.opensRoom, isTrue);
    expect(q.databaseKey, key);

    // After a relaunch too.
    final again = await Door.open(supportDir: dir, secure: secure, engine: fastEngine)..keepQuickKey = true;
    expect((await again.quickOpen())!.databaseKey, key);

    await again.eraseLocal();
    expect(secure.m.containsKey(Door.quickKeyName), isFalse);
    expect(await again.quickOpen(), isNull);
  });

  test('settings store survives reopen and writes atomically', () async {
    final f = File('${dir.path}/settings.bin');
    final a = FileSettingsStore(f);
    await a.write('k', [1, 2, 3]);
    expect(await FileSettingsStore(f).read('k'), [1, 2, 3]);
    expect(File('${f.path}.tmp').existsSync(), isFalse);
  });

  test('the private folder is removed on wipe', () async {
    final d = Directory('${dir.path}/cache/s/m')..createSync(recursive: true);
    File('${d.path}/x').writeAsBytesSync([1, 2, 3]);
    await FolderAreaData(Directory('${dir.path}/cache/s')).deleteAll();
    expect(Directory('${dir.path}/cache/s').existsSync(), isFalse);
  });

  group('private area', () {
    setUpAll(loadAppFonts);

    Widget app(Widget child) => MaterialApp(builder: (c, w) => RwScope(night: false, child: w!), home: child);

    testWidgets('first page saves the PIN; Esc twice hides and zeroes the key', (tester) async {
      await loadGrain(tester);
      final secure = MemSecure();
      late Door door;
      await tester.runAsync(() async => door = await Door.open(supportDir: dir, secure: secure, engine: fastEngine));
      var closed = 0;
      // The fast engine keeps the test quick; the real one is the default.
      Future<Uint8List> setPins(String room, String? decoy) => door.setPins(room: room, decoy: decoy, engine: fastEngine);
      await tester.pumpWidget(app(_TestArea(door: door, setPins: setPins, onClose: () => closed++)));
      await tester.pumpAndSettle();
      expect(find.text('A page for the two of you'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('confirm-pin')), '000000');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('save-pin')));
      await tester.pumpAndSettle();
      expect(find.textContaining('doesn\'t match'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('confirm-pin')), '246810');
      await tester.pump();
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const ValueKey('save-pin')));
        await Future<void>.delayed(const Duration(milliseconds: 500));
      });
      await tester.pumpAndSettle();
      expect(find.text('This page is just for the two of you.'), findsOneWidget);
      final state = tester.state<MarginAreaState>(find.byType(MarginArea));
      final key = state.key!;
      expect(key.any((b) => b != 0), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(closed, 1);
      expect(key.every((b) => b == 0), isTrue, reason: 'locked means keys zeroed (7.3)');
    });

    testWidgets('panic switch: Esc Esc drops to Practice and Shift+Z needs the PIN again; the decoy opens the study notebook', (tester) async {
      await loadGrain(tester);
      final secure = MemSecure();
      late Door door;
      await tester.runAsync(() async {
        door = await Door.open(supportDir: dir, secure: secure, engine: fastEngine);
        door.keepQuickKey = true;
        await door.setPins(room: '246810', engine: fastEngine);
      });
      expect(await tester.runAsync(door.quickOpen), isNotNull);
      var closed = 0;
      await tester.pumpWidget(app(MarginArea(
          door: door, outcome: EntryOutcome(showsCorrect: false, opensRoom: true, databaseKey: Uint8List.fromList(List.filled(32, 7))), close: () => closed++)));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(closed, 1);
      expect(await tester.runAsync(door.quickOpen), isNull, reason: 'whoever saw it can\'t just press Shift+Z');

      // A decoy added from inside the notes, with the real PIN to confirm; the key and Shift+Z come back with the PIN.
      expect(await tester.runAsync(() => door.changeDecoy(room: '111111', decoy: '135799', engine: fastEngine)), isFalse);
      expect(await tester.runAsync(() => door.changeDecoy(room: '246810', decoy: '135799', engine: fastEngine)), isTrue);
      final d = (await tester.runAsync(() => door.knock('135799')))!;
      expect(d.decoy && d.opensRoom && d.databaseKey == null, isTrue);
      final real = (await tester.runAsync(() => door.knock('246810')))!;
      expect(real.databaseKey, isNotNull);
      expect(await tester.runAsync(door.quickOpen), isNotNull);

      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(app(MarginArea(door: door, outcome: d, close: () => closed++,
          decoyBody: (c, lock) => StudyDesk(onLock: lock, clock: () => DateTime(2026, 12, 15, 18)))));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      expect(find.text('Doubt notes'), findsOneWidget, reason: 'titled exactly like the real notes');
      expect(find.textContaining('ILATE'), findsOneWidget);
      expect(find.byKey(const ValueKey('voice-call')), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('idle for the auto-lock time closes it', (tester) async {
      await loadGrain(tester);
      var closed = 0;
      final secure = MemSecure();
      late Door door;
      await tester.runAsync(() async => door = await Door.open(supportDir: dir, secure: secure, engine: fastEngine));
      await tester.pumpWidget(app(MarginArea(
          door: door, outcome: EntryOutcome(showsCorrect: false, opensRoom: true, databaseKey: Uint8List.fromList(List.filled(32, 7))),
          close: () => closed++, idle: const Duration(seconds: 120))));
      await tester.pump(const Duration(seconds: 119));
      expect(closed, 0);
      await tester.pump(const Duration(seconds: 2));
      expect(closed, 1);
    });

    testWidgets('the quarter panel stays open when you click into another app or leave it idle; full screen still hides', (tester) async {
      await loadGrain(tester);
      var closed = 0;
      final secure = MemSecure();
      late Door door;
      await tester.runAsync(() async => door = await Door.open(supportDir: dir, secure: secure, engine: fastEngine));
      Widget area(bool side) => app(PanelMode(
          side: side,
          child: MarginArea(
              door: door, outcome: EntryOutcome(showsCorrect: false, opensRoom: true, databaseKey: Uint8List.fromList(List.filled(32, 7))),
              close: () => closed++, idle: const Duration(seconds: 120))));
      await tester.pumpWidget(area(true));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(closed, 0, reason: 'switching apps leaves the panel open');
      await tester.pump(const Duration(minutes: 10));
      expect(closed, 0, reason: 'the panel does not time out');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpWidget(area(false));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(closed, 1, reason: 'full screen still hides when you switch apps (7.4)');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    });
  });
}

/// MarginArea with a door whose setPins uses the fast engine.
class _TestArea extends StatelessWidget {
  const _TestArea({required this.door, required this.setPins, required this.onClose});
  final Door door;
  final Future<Uint8List> Function(String room, String? decoy) setPins;
  final VoidCallback onClose;
  @override
  Widget build(BuildContext context) =>
      MarginArea(door: _FastDoor(door, setPins), outcome: const EntryOutcome(showsCorrect: false, opensRoom: true, newPin: '246810'), close: onClose);
}

class _FastDoor implements Door {
  _FastDoor(this.inner, this.fast);
  final Door inner;
  final Future<Uint8List> Function(String room, String? decoy) fast;
  @override
  Future<Uint8List> setPins({required String room, String? decoy, String? wipe, Uint8List? databaseKey, PinEngine? engine}) => fast(room, decoy);
  @override
  Future<void> forgetQuickKey() => inner.forgetQuickKey();
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

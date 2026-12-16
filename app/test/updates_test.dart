import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart' show AppLifecycleState, Stack;
import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/crypto/primitives.dart';
import 'package:rankwise/health/health.dart';
import 'package:rankwise/practice/updates.dart';
import 'package:rankwise/ui/widgets/move_sheet.dart';
import 'package:rankwise/ui/widgets/update_banner.dart';

import 'package:material_ui/material_ui.dart' show MaterialApp, Scaffold, ValueKey, Size;
import 'package:rankwise/ui/theme.dart';

/// A release built and signed as tools/release.sh does it.
class Release {
  Release._(this.kp, this.pub);
  final dynamic kp;
  final Uint8List pub;
  static Future<Release> make([int seed = 3]) async {
    final kp = await Prim.edFromSeed(List.filled(32, seed));
    return Release._(kp, await Prim.edPublic(kp));
  }

  Future<(String, Uint8List)> publish(String version, Uint8List apk, {String url = 'https://github.com/rankwise-app/downloads/releases/download/v/Rankwise.apk'}) async {
    final sha = hexOf(await Prim.sha256(apk));
    final sig = await Prim.edSign(kp, UpdateFeed.signedBytes(version, sha));
    return (jsonEncode({'version': version, 'url': url, 'sha256': sha, 'sig': base64.encode(sig)}), apk);
  }
}

void main() {
  late Directory dir;
  setUp(() async => dir = await Directory.systemTemp.createTemp('upd'));
  tearDown(() async => dir.delete(recursive: true));

  final feedUri = Uri.parse('https://rankwise.vercel.app/updates/android.json');

  Updater make(Release r, Map<String, Uint8List> net, {Health? h, Future<bool> Function(File)? inst, DateTime Function()? clock, String current = '1.4.2'}) => Updater(
        feed: feedUri,
        publicKey: r.pub,
        dir: Directory('${dir.path}/u'),
        current: current,
        get: (u) async => net[u.toString()] ?? (throw const HttpException('404')),
        installer: inst,
        health: h,
        clock: clock,
      );

  test('versions compare by number', () {
    expect(compareVersions('1.4.10', '1.4.9'), greaterThan(0));
    expect(compareVersions('1.4.2', '1.4.2'), 0);
    expect(compareVersions('2.0.0', '1.99.99'), greaterThan(0));
    expect(compareVersions('1.4.1', '1.4.2'), lessThan(0));
    expect(compareVersions('1.4.3.40', '1.4.3.39'), greaterThan(0));
    expect(compareVersions('1.4.3.40', '1.4.3.40'), 0);
    expect(compareVersions('1.4.3', '1.4.3.40'), lessThan(0));
  });

  test('the updater selects the signed build version and ignores a build already installed', () async {
    final release = await Release.make();
    final apk = Uint8List.fromList([1, 2, 3]);
    const url = 'https://rankwiser.vercel.app/dl/Rankwise-1.4.3.apk';
    final (legacy, _) = await release.publish('1.4.3', apk, url: url);
    final (build, _) = await release.publish('1.4.3.40', apk, url: url);
    final feed = jsonDecode(legacy) as Map<String, dynamic>
      ..['buildVersion'] = '1.4.3.40'
      ..['buildSig'] = (jsonDecode(build) as Map)['sig'];
    final net = {feedUri.toString(): utf8.encode(jsonEncode(feed)), url: apk};

    final older = make(release, net, current: '1.4.3.39');
    expect(await older.checkNow(), 'Rankwise 1.4.3.40 is ready. Tap Update.');
    expect(await older.readyFile!.readAsBytes(), apk);
    final installed = make(release, net, current: '1.4.3.40');
    expect(await installed.checkNow(), 'You have the newest version.');

    feed['buildVersion'] = '1.4.3.41';
    net[feedUri.toString()] = utf8.encode(jsonEncode(feed));
    expect(await installed.checkNow(), 'The update did not check out. Try again later.');
    feed.remove('buildSig');
    net[feedUri.toString()] = utf8.encode(jsonEncode(feed));
    expect(await installed.checkNow(), 'The update did not check out. Try again later.');
  });

  test('tidy keeps a downloaded APK with a higher build number', () async {
    final release = await Release.make();
    final updater = make(release, {}, current: '1.4.3.40');
    await updater.dir.create();
    final installed = await File('${updater.dir.path}/Rankwise-1.4.3.40.apk').writeAsBytes([1]);
    final newer = await File('${updater.dir.path}/Rankwise-1.4.3.41.apk').writeAsBytes([2]);
    await updater.tidy();
    expect(await installed.exists(), isFalse);
    expect(await newer.exists(), isTrue);
  });

  test('a signed newer release is downloaded, verified and waits for one tap', () async {
    final r = await Release.make();
    final apk = Uint8List.fromList(List.generate(4000, (i) => i * 7));
    final (feed, _) = await r.publish('1.4.3', apk);
    File? installed;
    final u = make(r, {feedUri.toString(): utf8.encode(feed), 'https://github.com/rankwise-app/downloads/releases/download/v/Rankwise.apk': apk},
        inst: (f) async {
      installed = f;
      return true;
    });
    await u.run();
    expect(u.ready?.version, '1.4.3');
    expect(await u.readyFile!.readAsBytes(), apk);
    expect(u.readyFile!.path, startsWith(dir.path), reason: 'app-private storage');
    expect(await u.install(), isTrue);
    expect(installed, isNotNull);
  });

  test('an older or equal release is ignored', () async {
    final r = await Release.make();
    final (feed, _) = await r.publish('1.4.2', Uint8List(10));
    final u = make(r, {feedUri.toString(): utf8.encode(feed)});
    expect(await u.check(), isNull);
  });

  test('test_UPD012_badSignatureRejected: a tampered file is deleted and never installed', () async {
    final r = await Release.make();
    final apk = Uint8List.fromList(List.generate(4000, (i) => i));
    final (feed, _) = await r.publish('1.4.3', apk);
    final evil = Uint8List.fromList(apk)..[100] ^= 1;
    final h = Health(deviceId: 'd1', platform: 'android', version: '1.4.2', os: '14', model: '');
    var installs = 0;
    final u = make(r, {feedUri.toString(): utf8.encode(feed), 'https://github.com/rankwise-app/downloads/releases/download/v/Rankwise.apk': evil},
        h: h, inst: (_) async => ++installs > 0);
    await u.run();
    expect(u.ready, isNull);
    expect(await u.install(), isFalse);
    expect(installs, 0);
    expect(Directory('${dir.path}/u').listSync().whereType<File>().where((f) => f.path.contains('.apk')), isEmpty, reason: 'deleted');
    expect(h.events.map((e) => e.code), contains('UPD-012'));
  });

  test('a feed signed with another key is rejected (UPD-012)', () async {
    final real = await Release.make(3), other = await Release.make(9);
    final (feed, _) = await other.publish('9.9.9', Uint8List(10));
    final h = Health(deviceId: 'd1', platform: 'android', version: '1.4.2', os: '14', model: '');
    final u = make(real, {feedUri.toString(): utf8.encode(feed)}, h: h);
    expect(await u.check(), isNull);
    expect(h.events.single.code, 'UPD-012');
  });

  test('a feed with a lowered version but a reused signature fails', () async {
    final r = await Release.make();
    final (feed, _) = await r.publish('1.4.3', Uint8List(10));
    final j = jsonDecode(feed) as Map<String, dynamic>..['version'] = '1.5.0';
    final u = make(r, {feedUri.toString(): utf8.encode(jsonEncode(j))});
    expect(await u.check(), isNull, reason: 'the version is inside the signature');
  });

  test('test_UPD013_installFailureReported', () async {
    final r = await Release.make();
    final apk = Uint8List.fromList(List.generate(100, (i) => i));
    final (feed, _) = await r.publish('1.4.3', apk);
    final h = Health(deviceId: 'd1', platform: 'android', version: '1.4.2', os: '14', model: '');
    final u = make(r, {feedUri.toString(): utf8.encode(feed), 'https://github.com/rankwise-app/downloads/releases/download/v/Rankwise.apk': apk},
        h: h, inst: (_) async => false);
    await u.run();
    expect(await u.install(), isFalse);
    expect(h.events.map((e) => e.code), contains('UPD-013'));
  });

  test('checks at most every 10 minutes, and checkNow checks at once', () async {
    final r = await Release.make();
    var now = DateTime(2026, 12, 13, 9);
    var fetches = 0;
    final (feed, _) = await r.publish('1.4.2', Uint8List(1));
    final u = Updater(feed: feedUri, publicKey: r.pub, dir: Directory('${dir.path}/u'), current: '1.4.2', clock: () => now,
        get: (_) async {
      fetches++;
      return utf8.encode(feed);
    });
    await u.run();
    now = now.add(const Duration(minutes: 5));
    await u.run();
    expect(fetches, 1);
    now = now.add(const Duration(minutes: 6));
    await u.run();
    expect(fetches, 2);
    expect(await u.checkNow(), 'You have the newest version.');
    expect(fetches, 3, reason: 'the button does not wait for the clock');
  });

  test('a ready update is not fetched again, and checkNow says so', () async {
    final r = await Release.make();
    var now = DateTime(2026, 12, 13, 9);
    var fetches = 0;
    final (feed, _) = await r.publish('1.4.3', Uint8List(1));
    final u = Updater(feed: feedUri, publicKey: r.pub, dir: Directory('${dir.path}/u2'), current: '1.4.2', clock: () => now,
        get: (x) async {
      fetches++;
      return x == feedUri ? utf8.encode(feed) : Uint8List(1);
    });
    expect(await u.checkNow(), contains('1.4.3 is ready'));
    final n = fetches;
    now = now.add(const Duration(hours: 1));
    await u.run();
    expect(fetches, n, reason: 'already downloaded and verified');
    expect(await u.checkNow(), contains('1.4.3 is ready'));
  });

  test('garbage, http links and bad hashes in the feed are refused', () {
    expect(UpdateFeed.parse('nope'), isNull);
    expect(UpdateFeed.parse(jsonEncode({'version': '1.4.3', 'url': 'http://x/a.apk', 'sha256': 'a' * 64, 'sig': 'AA=='})), isNull);
    expect(UpdateFeed.parse(jsonEncode({'version': '1.4.3', 'url': 'https://x/a.apk', 'sha256': 'zz', 'sig': 'AA=='})), isNull);
    expect(UpdateFeed.parse(jsonEncode({'version': '1.4', 'url': 'https://x/a.apk', 'sha256': 'a' * 64, 'sig': 'AA=='})), isNull);
  });

  testWidgets('the update card appears only when a verified update is ready, and one tap installs it', (tester) async {
    late Updater u;
    var taps = 0;
    final r = await tester.runAsync(Release.make);
    final apk = Uint8List.fromList(List.generate(64, (i) => i));
    final (feed, _) = (await tester.runAsync(() => r!.publish('1.4.3', apk)))!;
    await tester.runAsync(() async {
      u = make(r!, {feedUri.toString(): utf8.encode(feed), 'https://github.com/rankwise-app/downloads/releases/download/v/Rankwise.apk': apk},
          inst: (_) async => ++taps > 0);
    });
    await tester.pumpWidget(MaterialApp(builder: (c, w) => RwScope(night: false, child: w!), home: Scaffold(body: UpdateBanner(updater: u))));
    expect(find.byKey(const ValueKey('update-banner')), findsNothing);
    await tester.runAsync(() => u.run());
    await tester.pump();
    expect(find.text('Rankwise 1.4.3 is ready'), findsOneWidget);
    final card = tester.getRect(find.byKey(const ValueKey('update-banner')));
    expect(card.top, lessThan(40));
    expect(card.center.dx, closeTo(tester.view.physicalSize.width / tester.view.devicePixelRatio / 2, 1));
    await tester.tap(find.byKey(const ValueKey('update-go')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(taps, 1);
  });

  testWidgets('a ready update pops up on its own: Install installs, Later hides it until the app is opened again (Kira, 15 Dec)', (tester) async {
    late Updater u;
    var taps = 0;
    final r = await tester.runAsync(Release.make);
    final apk = Uint8List.fromList(List.generate(64, (i) => i));
    final (feed, _) = (await tester.runAsync(() => r!.publish('1.4.3', apk)))!;
    await tester.runAsync(() async {
      u = make(r!, {feedUri.toString(): utf8.encode(feed), 'https://github.com/rankwise-app/downloads/releases/download/v/Rankwise.apk': apk},
          inst: (_) async => ++taps > 0);
    });
    await tester.pumpWidget(MaterialApp(builder: (c, w) => RwScope(night: false, child: w!), home: Scaffold(body: Stack(children: [UpdatePrompt(updater: u)]))));
    expect(find.byKey(const ValueKey('update-prompt')), findsNothing);
    await tester.runAsync(() => u.poll());
    await tester.pump();
    expect(find.text('Update ready'), findsOneWidget);
    expect(find.text('Okay, update'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('update-later')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('update-prompt')), findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(find.byKey(const ValueKey('update-prompt')), findsOneWidget, reason: 'opening the app again shows it again');
    await tester.tap(find.byKey(const ValueKey('update-install')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(taps, 1);
  });

  testWidgets('test_UPD_cardBeforeDownload: the card shows as soon as the feed names a newer build, and Okay, update fetches then installs (Kira, 16 Dec)', (tester) async {
    late Updater u;
    var taps = 0;
    final r = await tester.runAsync(Release.make);
    final apk = Uint8List.fromList(List.generate(64, (i) => i));
    final (feed, _) = (await tester.runAsync(() => r!.publish('1.4.3', apk)))!;
    const apkUrl = 'https://github.com/rankwise-app/downloads/releases/download/v/Rankwise.apk';
    var apkUp = false;
    await tester.runAsync(() async {
      u = Updater(feed: feedUri, publicKey: r!.pub, dir: Directory('${dir.path}/u4'), current: '1.4.2',
          get: (x) async => x == feedUri ? utf8.encode(feed) : (x.toString() == apkUrl && apkUp ? apk : throw const HttpException('slow phone')),
          installer: (_) async => ++taps > 0);
    });
    await tester.pumpWidget(MaterialApp(builder: (c, w) => RwScope(night: false, child: w!), home: Scaffold(body: Stack(children: [UpdatePrompt(updater: u)]))));
    await tester.runAsync(() => u.poll());
    await tester.pump();
    expect(u.ready, isNull, reason: 'the file has not arrived');
    expect(find.byKey(const ValueKey('update-prompt')), findsOneWidget, reason: 'the card does not wait for the download');
    expect(find.text('Rankwise 1.4.3'), findsOneWidget);
    apkUp = true;
    await tester.tap(find.byKey(const ValueKey('update-install')));
    for (var i = 0; i < 50 && taps == 0; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
    expect(u.ready?.version, '1.4.3');
    expect(taps, 1, reason: 'installs once the file checks out');
  });

  test('Check for updates opens the card again after Later', () async {
    final r = await Release.make();
    final apk = Uint8List.fromList(List.generate(64, (i) => i));
    final (feed, _) = await r.publish('1.4.3', apk);
    final u = make(r, {feedUri.toString(): utf8.encode(feed), 'https://github.com/rankwise-app/downloads/releases/download/v/Rankwise.apk': apk});
    await u.poll();
    u.later();
    expect(u.hidden, isTrue);
    expect(await u.checkNow(), contains('1.4.3 is ready'));
    expect(u.hidden, isFalse);
  });

  test('poll asks the feed every time, but not while an update is already waiting', () async {
    final r = await Release.make();
    var fetches = 0;
    final (feed, _) = await r.publish('1.4.2', Uint8List(1));
    final now = DateTime(2026, 12, 13, 9);
    final u = Updater(feed: feedUri, publicKey: r.pub, dir: Directory('${dir.path}/u3'), current: '1.4.2', clock: () => now,
        get: (_) async {
      fetches++;
      return utf8.encode(feed);
    });
    await u.poll();
    await u.poll();
    expect(fetches, 2, reason: 'opening the app does not wait for the 10-minute clock');
  });

  testWidgets('the Mac move sheet moves once, explains a failure, and can be put off', (tester) async {
    var moves = 0, dismissed = 0;
    await tester.binding.setSurfaceSize(const Size(900, 700));
    await tester.pumpWidget(MaterialApp(
        builder: (c, w) => RwScope(night: false, child: w!),
        home: Scaffold(body: MoveSheet(move: () async => ++moves < 0, dismiss: () => dismissed++))));
    expect(find.text('Move Rankwise to Applications to finish installing'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('move-go')));
    await tester.pumpAndSettle();
    expect(moves, 1);
    expect(find.textContaining('Drag Rankwise from the disk image'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('move-later')));
    await tester.pumpAndSettle();
    expect(dismissed, 1);
  });
}

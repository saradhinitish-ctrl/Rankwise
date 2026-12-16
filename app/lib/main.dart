import 'ui/margin/study_desk.dart';
import 'margin/call_rtc.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show DartPluginRegistrant;

import 'sync/lost_device.dart';
import 'sync/beacon.dart';
import 'ui/widgets/date_knock.dart' show TodaySignal;
import 'package:geolocator/geolocator.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import 'practice/content.dart';
import 'practice/db.dart';
import 'practice/desk_card.dart';
import 'practice/desk_widget.dart';
import 'practice/os_notices.dart';
import 'practice/reminders.dart';
import 'practice/repo.dart';
import 'practice/study_notices.dart';
import 'practice/updates.dart';
import 'practice/forecast.dart';
import 'ui/widgets/move_sheet.dart';
import 'ui/app.dart';
import 'margin/desk_session.dart';
import 'sync/auth.dart';
import 'sync/firebase_config.dart';
import 'sync/rtdb.dart';
import 'sync/watch.dart';
import 'sync/pair_wipe.dart';
import 'crypto/identity.dart';
import 'vault/app_removal.dart';
import 'ui/margin/desk_host.dart';
import 'ui/margin/margin_area.dart';
import 'ui/margin/desk_art.dart' show DeskTextures;
import 'ui/widgets/paper.dart';
import 'ui/widgets/book.dart';
import 'vault/door.dart';
import 'vault/local_stores.dart';
import 'health/health.dart';
import 'health/report.dart' show buildNumber;
import 'margin/media_kit.dart';
import 'margin/record_voice.dart';
import 'margin/voice.dart';
import 'package:file_selector/file_selector.dart';
import 'ui/screens/settings.dart' show appVersion;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // 24.3: codes and numbers only. Crashes keep the error's type and code locations, never its text.
  final health = Health(deviceId: 'this', platform: Platform.isAndroid ? 'android' : 'macos', version: appVersion, os: Platform.operatingSystemVersion);
  final prevError = FlutterError.onError;
  FlutterError.onError = (d) {
    health.crash(d.exception, d.stack ?? StackTrace.empty);
    prevError?.call(d);
  };
  PlatformDispatcher.instance.onError = (e, st) {
    health.crash(e, st);
    return false;
  };
  WidgetsBinding.instance.addTimingsCallback((ts) {
    for (final t in ts) {
      if (t.totalSpan > const Duration(milliseconds: 34)) health.hitch(t.totalSpan);
    }
  });
  Faults.fromDefines(health);
  await Grain.load();
  await BookTextures.load();
  await DeskTextures.load();
  final content = await Content.load();
  final repo = PracticeRepo(await PracticeDb.open(), content);
  final config = await _config();
  studyForecast.value = int.tryParse(await repo.db.setting('forecast') ?? '');
  void setForecast(int? i) {
    studyForecast.value = i;
    unawaited(repo.db.setSetting('forecast', i == null ? '' : '$i'));
  }
  final secure = PlatformSecureStore();
  WatchRecord? record = WatchRecord.decode(await secure.read(WatchRecord.storeKey));
  final net = config == null ? null : PairWipeNetwork(config, () => record);
  final door = await Door.open(
    supportDir: await getApplicationSupportDirectory(),
    secure: secure,
    network: net,
    signWipeCommand: () async => record?.wipe ?? Uint8List(0),
    resetAllowed: net?.resetGranted,
  );
  // After any wipe (wrong PINs, wipe PIN, another device) the weather mark goes with everything else.
  if (studyForecast.value != null && (door.gate.pins == null || await door.gate.wipe.isClosed)) {
    studyForecast.value = null;
    await repo.db.setSetting('forecast', '');
  }
  door.keepQuickKey = !Platform.isAndroid; // Shift+Z on the Mac (Kira's request)
  // 17.3: an install that was told to remove itself keeps trying at every launch.
  if (await door.removalPending) unawaited(AppRemoval.request());
  final pool = ReminderPool.parse(await rootBundle.loadString('assets/content/notifications.json'));
  final closePrivate = ValueNotifier<int>(0);
  final background = await Background.start(repo: repo, pool: pool, config: config, secure: secure, door: door, closePrivate: closePrivate,
      onRecord: (w) => record = w, health: health);
  // Too many wrong PINs erased this device only: stop pinging for lines it can no longer read.
  door.gate.onLocalWipe = () async {
    record = null;
    studyForecast.value = null;
    await repo.db.setSetting('forecast', '');
    await background.stopWatch();
    closePrivate.value++;
  };

  Future<bool> checkPhrase(List<String> words) async {
    final mine = record?.rootId;
    if (mine == null) return false;
    try {
      return await (await PersonRoot.fromPhrase(words)).rootId() == mine;
    } catch (_) {
      return false;
    }
  }

  Future<void> eraseEverything() async {
    setForecast(null);
    await door.eraseEverything();
    health.reset();
    record = null;
    await background.stopWatch();
    closePrivate.value++;
    background.notices.opened.value = 'today';
    await AppRemoval.request();
  }

  // 19.4: Android checks the signed feed once a day; release builds carry the site and the public key as defines.
  Updater? updater;
  if (Platform.isAndroid && updatePublicKey.isNotEmpty && siteBase.isNotEmpty) {
    final u = Updater(
      feed: Uri.parse('$siteBase/updates/android.json'),
      publicKey: base64.decode(updatePublicKey),
      dir: Directory('${(await getApplicationSupportDirectory()).path}/updates'),
      // The build number makes every cloud build an update: 1.4.2.57 is newer than 1.4.2.56.
      current: '$appVersion.$buildNumber',
      installer: NativeInstaller.install,
      health: health,
    );
    updater = u;
    unawaited(u.tidy().then((_) => u.poll())); // every opening asks the feed at once, whatever the 10-minute clock says
    Timer.periodic(Updater.soon, (_) => u.poll()); // an update shows within two minutes of being published
  }

  // Settings > Check for updates. Android asks the feed; the Mac asks Sparkle (which shows its own window).
  Future<String> Function()? checkUpdates;
  if (updater != null) {
    checkUpdates = updater.checkNow;
  } else if (Platform.isMacOS) {
    checkUpdates = () async {
      try {
        final ok = await const MethodChannel('in.rankwise/update').invokeMethod<bool>('check') ?? false;
        return ok ? '' : 'Updates are not set up in this build.';
      } catch (_) {
        return 'Updates are not set up in this build.';
      }
    };
  }

  final translocated = Platform.isMacOS && await MoveToApplications.needed();

  runApp(RankwiseApp(
    appearance: await RankwiseApp.savedAppearance(repo),
    updater: updater,
    onCheckUpdates: checkUpdates,
    moveToApplications: translocated ? MoveToApplications.move : null,
    content: content,
    repo: repo,
    onEntry: door.knock,
    quickOpen: Platform.isAndroid ? null : door.quickOpen,
    routes: background.notices.opened,
    closePrivate: closePrivate,
    privateBuilder: (context, outcome, close) => MarginArea(
      door: door,
      outcome: outcome,
      close: close,
      checkPhrase: checkPhrase,
      decoyBody: (context, lock) => StudyDesk(onLock: lock, store: FileThreadStore(File('${door.privateDir.parent.path}/n.json'))),
      body: (context, key, lock, {restore}) => DeskLoader(
        onLock: lock,
        restoreWords: restore,
        // Kira, 16 Dec: no pair is started from the PIN screen any more; a new device shows only the space for a code.
        startInvite: false,
        onClosed: () {
          background.notices.privateOpen = false;
          background.deskTurn.privateOpen = false;
        },
        create: () {
          background.notices.privateOpen = true;
          background.deskTurn.privateOpen = true;
          return DeskSession(
            dir: door.privateDir,
            key: key,
            config: config,
            platform: Platform.isAndroid ? 'android' : 'macos',
            deviceName: Platform.isAndroid ? 'Phone' : 'Mac',
            onRemoved: () async {
              setForecast(null);
              await door.eraseLocal();
            },
            onForecast: setForecast,
            locate: _locate,
            secure: secure,
            onWatch: background.watchChanged,
            cueChoices: [for (final c in pool.cues) c.term],
            onEraseEverything: eraseEverything,
            health: health,
            voicePlayer: NativeVoicePlayer.new,
            callMedia: RtcCallMedia.new,
            voiceRecorder: RecordVoiceRecorder.new,
            pickFiles: _pickFiles,
            exportFile: _exportFile,
            changeDecoy: (room, decoy) => door.changeDecoy(room: room, decoy: decoy),
          );
        },
      ),
    ),
  ));
}

/// Everything that runs while Practice is on screen or the window is closed (14.4): the daily study reminder,
/// Android home-screen widget: the background check DeskWidget.kt runs every 15 minutes in its own engine.
@pragma('vm:entry-point')
Future<void> deskWidgetCheck() async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  await deskWidgetBackgroundCheck(const MethodChannel('in.rankwise/desk'));
}

/// Android live widget: DeskLiveService keeps this running in its own engine for instant green.
@pragma('vm:entry-point')
Future<void> deskWidgetLive() async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  await deskWidgetLiveRun(const MethodChannel('in.rankwise/desk'));
}

/// the mailbox watch that turns new lines into pings, and on Android the ongoing study-goal notification.
class Background {
  Background._(this.repo, this.notices, this.config, this.sink, this.door, this.closePrivate, this.onRecord, this.health);
  final Health health;
  final PracticeRepo repo;
  final StudyNotices notices;
  final FirebaseConfig? config;
  final OsNoticeSink? sink;
  final Door door;
  final ValueNotifier<int> closePrivate;
  final void Function(WatchRecord?) onRecord;
  MailboxWatch? _watch;
  Rtdb? _db;

  /// The desk card's turn mark (Mac). Fed by the same mailbox watch as pings, whatever the ping settings.
  late final DeskTurn deskTurn = DeskTurn(load: () => repo.db.setting(DeskSettings.mark), save: (m) => repo.db.setSetting(DeskSettings.mark, m));
  void _startDesk() {
    final android = Platform.isAndroid;
    if (!Platform.isMacOS && !android) return;
    DeskCard(
      // Android: the home-screen widget gets the card drawn here, and the state its background check needs.
      payload: android
          ? (f) async {
              final p = await repo.snapshot();
              await DeskWidgetState(
                on: f.on,
                exam: DeskSettings.examFrom(await repo.db.setting(DeskSettings.exam)),
                done: p.solvedToday,
                goal: p.dailyGoal,
                streak: p.streak,
                day: DeskWidgetState.dayOf(DateTime.now()),
                mark: deskTurn.mark,
              ).save();
              return deskWidgetPayload(f);
            }
          : null,
      turn: deskTurn,
      onOpen: () => notices.tapped('today'),
      onQuit: () {
        closePrivate.value++;
        notices.tapped('today');
      },
      face: (turn) async => DeskFace.build(
        on: await repo.db.setting(DeskSettings.on) != 'off',
        exam: DeskSettings.examFrom(await repo.db.setting(DeskSettings.exam)),
        now: DateTime.now(),
        p: await repo.snapshot(),
        turn: turn,
      ),
    ).start();
  }

  static Future<Background> start({required PracticeRepo repo, required ReminderPool pool, required FirebaseConfig? config, required PlatformSecureStore secure,
      required Door door, required ValueNotifier<int> closePrivate, required void Function(WatchRecord?) onRecord, required Health health}) async {
    late final StudyNotices notices;
    OsNoticeSink? sink;
    try {
      sink = await OsNoticeSink.start((route) => notices.tapped(route));
    } catch (e) {
      debugPrint('notifications unavailable: $e');
    }
    notices = StudyNotices(
      sink: sink ?? _NoSink(),
      writer: ReminderWriter(pool, repo.content),
      facts: () => ReminderFacts.from(repo, DateTime.now()),
      loadMemory: () async => ReminderMemory.fromJson(await repo.db.setting('reminderMemo')),
      saveMemory: (m) => repo.db.setSetting('reminderMemo', m.toJson()),
    );
    final b = Background._(repo, notices, config, sink, door, closePrivate, onRecord, health);
    final allowed = await sink?.permitted().catchError((_) => null);
    if (allowed == false) {
      health.report(HCode.ntf007);
    } else if (allowed == true) {
      health.ok(Part.notices);
    }
    final last = int.tryParse(await repo.db.setting('reminderDay') ?? '');
    ReminderClock(
      fire: () async {
        await notices.study();
      },
      minuteOfDay: () async {
        final v = await repo.db.setting('reminderTime');
        // Off until the person turns it on in Settings: the only pings are from the other person (Kira's request).
        return (v == null || v.isEmpty) ? null : int.tryParse(v);
      },
      lastDay: last,
      saveLastDay: (d) => repo.db.setSetting('reminderDay', '$d'),
    ).start();
    await b._service();
    b._startDesk();
    // 17.4: a wiped install never connects to the pair again.
    final w = WatchRecord.decode(await secure.read(WatchRecord.storeKey));
    if (w != null && !await door.gate.wipe.isClosed) b.watchChanged(w);
    return b;
  }

  Future<void> stopWatch() async {
    _beacon?.dispose();
    _beacon = null;
    TodaySignal.fire = null;
    final w = _watch;
    _watch = null;
    await w?.stop();
    _db?.close();
    _db = null;
    await notices.clearPings();
    await deskTurn.clear();
  }

  /// 17.5: another device wiped. Shred here at once, silently, close the area, and remove the app (17.2 step 5).
  Future<void> _tombstone() async {
    try {
      if (!await door.gate.wipe.checkTombstoneAndWipe()) return;
    } catch (_) {
      health.report(HCode.wip019); // retried on the next tombstone check or launch
      return;
    }
    health.reset();
    onRecord(null);
    studyForecast.value = null;
    await repo.db.setSetting('forecast', '');
    await stopWatch();
    closePrivate.value++;
    await door.markRemoval();
    await AppRemoval.request();
  }

  /// Lost device, erase: another of my devices unlinked this one. Erase the private area here at once, without a PIN,
  /// and close it if it is open. Only this device's copy goes; Practice and every other device are untouched.
  Future<void> _unlinked() async {
    try {
      await door.eraseLocal();
      await door.settings.delete(HoldState.key);
    } catch (_) {
      return; // tried again on the next check or launch
    }
    health.reset();
    onRecord(null);
    await stopWatch();
    closePrivate.value++;
  }

  /// Lost device, hold: a signed hold from one of my devices closes the private area here and the main PIN stops
  /// opening it (the Mac quick key too) until a release arrives.
  Future<void> _held(LostDeviceCheck lost, Object? box) async {
    final now = await lost.apply(box).catchError((_) => null);
    if (now != null && now.on) closePrivate.value++;
  }

  /// Silent SOS, receiving while locked: a new signal pings like a new line (nothing more shows outside the private
  /// area); the first at once, then at most every 5 minutes while it stays on.
  final Set<Object?> _beaconSeen = {};
  DateTime? _beaconPingAt;
  void _beaconPing(Object? box) {
    if (box is! Map) return;
    // "That phone is theirs" (Kira, 16 Dec): an ordinary study reminder; opening the app switches the phone over.
    final marks = [for (final e in box.entries) if (SwitchCommand.decode(e.value) != null && _beaconSeen.add(e.key)) e.key];
    if (marks.isNotEmpty) unawaited(notices.arrival(DateTime.now()));
    final fresh = [for (final e in box.entries) if (Beacon.isBeacon(e.value) && _beaconSeen.add(e.key)) e.key];
    if (fresh.isEmpty) return;
    final now = DateTime.now();
    if (_beaconPingAt != null && now.difference(_beaconPingAt!) < const Duration(minutes: 5)) return;
    _beaconPingAt = now;
    unawaited(notices.arrival(now));
  }

  /// Silent SOS, sending: the Today gesture. Works with the private area locked.
  BeaconSender? _beacon;
  Future<bool?> _fireBeacon(Rtdb db) async {
    final kit = BeaconKit.decode(await door.secure.read(BeaconKit.storeKey));
    if (kit == null || kit.theirUids.isEmpty) return null;
    final old = _beacon;
    final b = (old != null && old.active) ? old : (_beacon = BeaconSender(db: db, kit: kit, place: _place));
    return b.toggle();
  }

  static Future<Place?> _place() async {
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) return null;
      final p = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 8)));
      return (lat: p.latitude, lon: p.longitude, accuracy: p.accuracy);
    } catch (_) {
      try {
        final p = await Geolocator.getLastKnownPosition();
        return p == null ? null : (lat: p.latitude, lon: p.longitude, accuracy: p.accuracy);
      } catch (_) {
        return null;
      }
    }
  }

  /// Android keeps the connection alive in the background only when "Stay connected" is on (default off), because
  /// Android then shows a small notice for it. Otherwise no service runs and nothing is shown but pings.
  bool _stay = false;
  Future<void> _service() async {
    if (!Platform.isAndroid || sink == null) return;
    if (_stay) {
      await sink!.keepAlive('JEE Main · daily practice is on'); // reads like study, never "connected" (Kira, 16 Dec)
    } else {
      await sink!.stopKeepAlive();
    }
  }

  void watchChanged(WatchRecord w) {
    onRecord(w);
    if (w.stay != _stay) {
      _stay = w.stay;
      unawaited(_service());
    }
    notices
      ..cue = ReminderPool.cueFor(w.cue, notices.writer.pool)
      ..pingHere = w.pingHere;
    final cfg = config;
    if (cfg == null) return;
    final old = _watch;
    if (old != null && old.record.pid == w.pid && old.record.uid == w.uid) {
      old.record = w;
      return;
    }
    unawaited(old?.stop());
    _db?.close();
    final auth = FirebaseAuthClient(cfg)..restore(uid: w.uid, refreshToken: w.refreshToken);
    final db = _db = Rtdb(cfg, auth);
    final rid = w.rootId;
    final lost = rid == null
        ? null
        : LostDeviceCheck(
            db: db, pid: w.pid, uid: w.uid, rootId: rid,
            read: () async => HoldState.decode(await door.settings.read(HoldState.key)),
            write: (h) => door.settings.write(HoldState.key, h.encode()));
    _watch = MailboxWatch(db: db, record: w, onArrival: (at) => unawaited(notices.arrival(at)), onReadElsewhere: () {
      unawaited(notices.clearPings());
      unawaited(deskTurn.clear());
    }, onFresh: (keys) => unawaited(deskTurn.fresh(keys)),
        pollEvery: Platform.isMacOS ? const Duration(seconds: 10) : null,
        onTombstone: () => unawaited(_tombstone()),
        onUnlinked: () => unawaited(_unlinked()),
        onSignals: (box) {
          _beaconPing(box);
          if (lost != null) unawaited(_held(lost, box));
        })
      ..start();
    TodaySignal.fire = () => _fireBeacon(db);
  }
}

class _NoSink implements NoticeSink {
  @override
  Future<void> show(int id, String text, String route) async {}
  @override
  Future<void> cancel(int id) async {}
}

/// Sync settings from config/firebase.json (not secret, 27.3). An empty file means this build isn't set up yet.
Future<FirebaseConfig?> _config() async {
  try {
    return FirebaseConfig.parse(await rootBundle.loadString('config/firebase.json'));
  } catch (_) {
    return null;
  }
}

/// The paperclip (11.15): the system picker, read straight into memory.
Future<List<Picked>> _pickFiles() async {
  final files = await openFiles();
  return [for (final f in files.take(MediaKit.maxPerSend)) Picked(f.name, await f.readAsBytes(), mime: f.mimeType)];
}

/// "Export…" (leak row 28): the only path out, to a place the person picks.
Future<bool> _exportFile(String name, Uint8List bytes) async {
  final at = await getSaveLocation(suggestedName: name);
  if (at == null) return false;
  await File(at.path).writeAsBytes(bytes, flush: true);
  return true;
}

/// Where this device is, for place letters only; asked when a letter is tapped or a place is marked, never in the
/// background. Null when location is off or refused.
Future<(double, double)?> _locate() async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) return null;
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
    if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) return null;
    final at = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 15)));
    return (at.latitude, at.longitude);
  } catch (_) {
    return null;
  }
}

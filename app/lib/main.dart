import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import 'practice/content.dart';
import 'practice/db.dart';
import 'practice/os_notices.dart';
import 'practice/reminders.dart';
import 'practice/repo.dart';
import 'practice/study_notices.dart';
import 'ui/app.dart';
import 'margin/desk_session.dart';
import 'sync/auth.dart';
import 'sync/firebase_config.dart';
import 'sync/rtdb.dart';
import 'sync/watch.dart';
import 'ui/margin/desk_host.dart';
import 'ui/margin/margin_area.dart';
import 'ui/margin/desk_art.dart' show DeskTextures;
import 'ui/widgets/paper.dart';
import 'vault/door.dart';
import 'vault/local_stores.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Grain.load();
  await DeskTextures.load();
  final content = await Content.load();
  final repo = PracticeRepo(await PracticeDb.open(), content);
  final config = await _config();
  final secure = PlatformSecureStore();
  final door = await Door.open(supportDir: await getApplicationSupportDirectory(), secure: secure);
  final pool = ReminderPool.parse(await rootBundle.loadString('assets/content/notifications.json'));
  final background = await Background.start(repo: repo, pool: pool, config: config, secure: secure);

  runApp(RankwiseApp(
    content: content,
    repo: repo,
    onEntry: door.knock,
    routes: background.notices.opened,
    privateBuilder: (context, outcome, close) => MarginArea(
      door: door,
      outcome: outcome,
      close: close,
      body: (context, key, lock) => DeskLoader(
        onLock: lock,
        onClosed: () => background.notices.privateOpen = false,
        create: () {
          background.notices.privateOpen = true;
          return DeskSession(
            dir: door.privateDir,
            key: key,
            config: config,
            platform: Platform.isAndroid ? 'android' : 'macos',
            deviceName: Platform.isAndroid ? 'Phone' : 'Mac',
            onRemoved: door.eraseLocal,
            secure: secure,
            onWatch: background.watchChanged,
            cueChoices: [for (final c in pool.cues) c.term],
          );
        },
      ),
    ),
  ));
}

/// Everything that runs while Practice is on screen or the window is closed (14.4): the daily study reminder,
/// the mailbox watch that turns new lines into pings, and on Android the ongoing study-goal notification.
class Background {
  Background._(this.repo, this.notices, this.config, this.sink);
  final PracticeRepo repo;
  final StudyNotices notices;
  final FirebaseConfig? config;
  final OsNoticeSink? sink;
  MailboxWatch? _watch;
  Rtdb? _db;

  static Future<Background> start({required PracticeRepo repo, required ReminderPool pool, required FirebaseConfig? config, required PlatformSecureStore secure}) async {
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
    final b = Background._(repo, notices, config, sink);
    final last = int.tryParse(await repo.db.setting('reminderDay') ?? '');
    ReminderClock(
      fire: () async {
        await notices.study();
      },
      minuteOfDay: () async {
        final v = await repo.db.setting('reminderTime');
        unawaited(b._goal());
        return v == null ? 18 * 60 : (v.isEmpty ? null : int.tryParse(v));
      },
      lastDay: last,
      saveLastDay: (d) => repo.db.setSetting('reminderDay', '$d'),
    ).start();
    await b._goal();
    final w = WatchRecord.decode(await secure.read(WatchRecord.storeKey));
    if (w != null) b.watchChanged(w);
    return b;
  }

  /// Android keeps one quiet, useful notification so the connection survives in the background (14.4).
  Future<void> _goal() async {
    if (!Platform.isAndroid || sink == null) return;
    final s = await repo.snapshot();
    await sink!.keepAlive('Today: ${s.solvedToday} of ${s.dailyGoal} questions · ${s.streak}-day streak');
  }

  void watchChanged(WatchRecord w) {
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
    _watch = MailboxWatch(db: db, record: w, onArrival: (at) => unawaited(notices.arrival(at)), onReadElsewhere: () => unawaited(notices.clearPings()))
      ..start();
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
    final j = jsonDecode(await rootBundle.loadString('config/firebase.json')) as Map<String, dynamic>;
    return j['apiKey'] == null ? null : FirebaseConfig.fromJson(j);
  } catch (_) {
    return null;
  }
}

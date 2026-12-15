import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../sync/auth.dart';
import '../sync/firebase_config.dart';
import '../sync/rtdb.dart';
import '../sync/watch.dart';
import '../vault/local_stores.dart';
import 'desk_card.dart';
import 'desk_paint.dart';
import 'progress.dart';

/// The Android home-screen version of the desk card (Kira, 15 Dec). The app draws the card (DeskPaint) and hands
/// the pictures to the widget; while the app isn't running, a background check every 15 minutes (DeskWidget.kt,
/// Android's shortest interval) looks at this phone's mailbox the way the locked watch does and redraws.
///
/// What the background check needs between runs, kept in a small file next to the app's other data: the card's
/// settings and today's figures as last seen by the app, and the turn mark. No key, no content.
class DeskWidgetState {
  DeskWidgetState({this.on = true, required this.exam, this.done = 0, this.goal = 20, this.streak = 0, required this.day, this.mark});
  final bool on;
  final DateTime exam;
  final int done, goal, streak;

  /// The day [done] counts (yyyy-mm-dd): another day starts again at 0.
  final String day;
  final String? mark;

  static String dayOf(DateTime d) => DeskSettings.examText(d);

  Map<String, Object?> toJson() =>
      {'on': on, 'exam': DeskSettings.examText(exam), 'done': done, 'goal': goal, 'streak': streak, 'day': day, 'mark': mark};

  static DeskWidgetState? fromJson(String? s) {
    if (s == null) return null;
    try {
      final j = jsonDecode(s) as Map<String, dynamic>;
      return DeskWidgetState(
          on: j['on'] as bool? ?? true,
          exam: DeskSettings.examFrom(j['exam'] as String?),
          done: j['done'] as int? ?? 0,
          goal: j['goal'] as int? ?? 20,
          streak: j['streak'] as int? ?? 0,
          day: j['day'] as String? ?? '',
          mark: j['mark'] as String?);
    } catch (_) {
      return null;
    }
  }

  /// The face to draw now: today's count starts again on a new day.
  DeskFace face(DateTime now, {required bool turn}) => DeskFace.build(
      on: on,
      exam: exam,
      now: now,
      p: ProgressSnapshot(solvedToday: day == dayOf(now) ? done : 0, dailyGoal: goal, streak: streak),
      turn: turn);

  static Future<File> _file() async => File('${(await getApplicationSupportDirectory()).path}/desk_widget.json');
  static Future<DeskWidgetState?> load() async {
    try {
      final f = await _file();
      return fromJson(await f.exists() ? await f.readAsString() : null);
    } catch (_) {
      return null;
    }
  }

  Future<void> save() async => (await _file()).writeAsString(jsonEncode(toJson()), flush: true);
}

/// The widget's payload: the card drawn for day and night (the launcher picks by its own theme) and whether it's on.
Future<Map<String, Object?>> deskWidgetPayload(DeskFace f) async =>
    {'on': f.on, 'day': await DeskPaint.png(f, night: false), 'night': await DeskPaint.png(f, night: true), 'turn': f.turn};

/// Whether it's my turn, decided without the app: a flagged line from the other person waits in this phone's
/// mailbox, newer than the mark (dealt with) and newer than my last read on any of my devices.
bool turnFrom({required List<({String key, int t})> waiting, required String? mark, required int readAt}) =>
    waiting.any((w) => (mark == null || w.key.compareTo(mark) > 0) && w.t > readAt);

/// One background check (Android, every 15 minutes while the app isn't running). Always ends with 'done'.
Future<void> deskWidgetBackgroundCheck(MethodChannel ch) async {
  try {
    final st = await DeskWidgetState.load();
    if (st == null) return; // the app hasn't drawn the card yet; nothing to update
    if (!st.on) {
      await ch.invokeMethod('show', {'on': false});
      return;
    }
    var turn = false;
    final w = WatchRecord.decode(await PlatformSecureStore().read(WatchRecord.storeKey));
    final cfg = FirebaseConfig.parse(await rootBundle.loadString('config/firebase.json'));
    if (w != null && cfg != null) {
      final auth = FirebaseAuthClient(cfg)..restore(uid: w.uid, refreshToken: w.refreshToken);
      final db = Rtdb(cfg, auth);
      try {
        final watch = MailboxWatch(db: db, record: w, onArrival: (_) {}, onReadElsewhere: () {});
        await watch.refreshDevices();
        final waiting = await watch.waitingFromThem(after: st.mark);
        final c = await db.get('p/${w.pid}/c');
        var readAt = 0;
        if (c is Map) {
          for (final uid in {w.uid, ...watch.record.ownUids}) {
            final v = c[uid];
            final t = v is Map ? v['t'] : null;
            if (t is int && t > readAt) readAt = t;
          }
        }
        turn = turnFrom(waiting: waiting, mark: st.mark, readAt: readAt);
      } finally {
        db.close();
        auth.close();
      }
    }
    await ch.invokeMethod('show', await deskWidgetPayload(st.face(DateTime.now(), turn: turn)));
  } catch (_) {
    // Offline or not set up: the widget keeps its last picture.
  } finally {
    await ch.invokeMethod('done');
  }
}

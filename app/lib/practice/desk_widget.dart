import 'dart:async';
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

/// The widget's payload, for day and night (the launcher picks by its own theme): the card in two slices, so each
/// part can change on a tap without the app. Above: the label and the countdown, once per unit (months, weeks,
/// days). Below: the rules, bar and bottom line, once per info (today, exam date, formula). Every slice carries the
/// same turn mark. Plus the line for the quiet notice that keeps the live card running.
Future<Map<String, Object?>> deskWidgetPayload(DeskFace f) async {
  final out = <String, Object?>{'on': f.on, 'turn': f.turn, 'line': f.line};
  for (final night in [false, true]) {
    final t = night ? 'night' : 'day';
    out['up_$t'] = [
      for (var i = 0; i < f.counts.length.clamp(1, 3); i++)
        await DeskPaint.band(f, night: night, top: 0, bottom: DeskPaint.split, count: i),
    ];
    out['low_$t'] = [
      for (var i = 0; i < DeskPaint.infos; i++)
        await DeskPaint.band(f, night: night, top: DeskPaint.split, bottom: DeskPaint.height, info: i),
    ];
  }
  return out;
}

/// Whether it's my turn, decided without the app: a flagged line from the other person waits in this phone's
/// mailbox, newer than the mark (dealt with) and newer than my last read on any of my devices.
bool turnFrom({required List<({String key, int t})> waiting, required String? mark, required int readAt}) =>
    waiting.any((w) => (mark == null || w.key.compareTo(mark) > 0) && w.t > readAt);

/// Whether it's my turn now, from this phone's mailbox and my read cursors (no key, no content).
Future<bool> deskTurnNow(Rtdb db, MailboxWatch watch, String? mark) async {
  final w = watch.record;
  final waiting = await watch.waitingFromThem(after: mark);
  if (waiting.isEmpty) return false;
  final c = await db.get('p/${w.pid}/c');
  var readAt = 0;
  if (c is Map) {
    for (final uid in {w.uid, ...w.ownUids}) {
      final v = c[uid];
      final t = v is Map ? v['t'] : null;
      if (t is int && t > readAt) readAt = t;
    }
  }
  return turnFrom(waiting: waiting, mark: mark, readAt: readAt);
}

/// The live widget (Android, Kira's choice of instant green): runs for as long as DeskLiveService keeps it, in its own
/// engine, with the mailbox stream open. Every change to the mailbox or to my read cursors, and once a minute, it
/// decides the turn again and sends a new picture when anything changed.
Future<void> deskWidgetLiveRun(MethodChannel ch) async {
  DeskFace? sent;
  var busy = false, again = false;
  MailboxWatch? watch;
  Rtdb? db;
  Future<void> decide() async {
    if (busy) {
      again = true;
      return;
    }
    busy = true;
    try {
      do {
        again = false;
        final st = await DeskWidgetState.load();
        if (st == null) continue;
        var turn = false;
        final wt = watch, d = db;
        if (wt != null && d != null) {
          try {
            turn = await deskTurnNow(d, wt, st.mark);
          } catch (_) {
            turn = sent?.turn ?? false; // offline for a moment: keep what was shown
          }
        }
        final f = st.face(DateTime.now(), turn: turn);
        if (f == sent) continue;
        sent = f;
        await ch.invokeMethod('show', f.on ? await deskWidgetPayload(f) : {'on': false});
      } while (again);
    } finally {
      busy = false;
    }
  }

  Timer.periodic(const Duration(minutes: 1), (_) => unawaited(decide()));
  // Waits for the app to have been set up (pairing, sync settings); checks again every minute until then.
  while (watch == null) {
    try {
      final w = WatchRecord.decode(await PlatformSecureStore().read(WatchRecord.storeKey));
      final cfg = FirebaseConfig.parse(await rootBundle.loadString('config/firebase.json'));
      if (w != null && cfg != null) {
        final auth = FirebaseAuthClient(cfg)..restore(uid: w.uid, refreshToken: w.refreshToken);
        final d = db = Rtdb(cfg, auth);
        final wt = watch = MailboxWatch(
            db: d,
            record: w,
            onArrival: (_) => unawaited(decide()),
            onReadElsewhere: () => unawaited(decide()),
            onMailbox: () => unawaited(decide()),
            pollEvery: const Duration(seconds: 30));
        wt.start();
        await wt.refreshDevices();
      }
    } catch (_) {}
    await decide();
    if (watch == null) await Future<void>.delayed(const Duration(minutes: 1));
  }
}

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
        turn = await deskTurnNow(db, watch, st.mark);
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

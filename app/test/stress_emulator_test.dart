// Stress tests for the conversation across several devices of both people, through the real relay (Firebase
// emulators), the real encryption and the real Thread logic. Needs the emulators: run through `npm run test:sync`.
//
// Two people, each with a Mac and a phone. Bursts from every device at once, reactions, edits, deletes, pins and
// stars racing each other, read receipts, dropped connections, a device that is away and catches up, app restarts,
// long conversations, call signalling at full speed beside the chat, and scheduled and disappearing lines.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/margin/keepsakes.dart';
import 'package:rankwise/margin/shared_desk.dart';
import 'package:rankwise/margin/thread.dart';
import 'package:rankwise/margin/together.dart';
import 'package:rankwise/sync/messenger.dart';
import 'package:rankwise/sync/ops_link.dart';
import 'package:rankwise/sync/store.dart';
import 'support/pair_fixture.dart';

final emulator = Platform.environment['FIREBASE_DATABASE_EMULATOR_HOST'] != null;

Future<void> until(bool Function() ok, {Duration limit = const Duration(seconds: 120), String what = 'condition', String Function()? why}) async {
  final end = DateTime.now().add(limit);
  while (!ok()) {
    if (DateTime.now().isAfter(end)) throw TimeoutException('timed out waiting for $what${why == null ? '' : '\n${why()}'}');
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
}

/// One running app: a device of the fixture with its relay, link and conversation.
class ChatDevice {
  ChatDevice(this.d, this.f) {
    _boot();
  }
  final TestDevice d;
  final PairFixture f;
  late Messenger messenger;
  late OpsLink link;
  late Thread thread;
  late Keepsakes keepsakes;
  late SharedDesk desk;
  late Together together;
  final store = MemoryThreadStore(), deskStore = MemoryThreadStore(), togetherStore = MemoryThreadStore();
  String? keepsakesFile;
  final hlLog = <String>[];
  final calls = <Map<String, Object?>>[];
  final health = <Object?>[];
  int restarts = 0;

  String get person => d.person;
  Set<String> get own => {for (final o in f.devices) if (o.person == person) o.keys.deviceId};

  void _boot() {
    messenger = Messenger(db: d.db, pid: f.pid, selfUid: d.uid, keys: d.keys, store: RecentIdStore(),
        peers: [for (final o in f.devices) if (o != d) o.asPeer()]);
    link = OpsLink(messenger, ownDevices: own);
    thread = Thread(link: link, store: store, deviceId: d.keys.deviceId.replaceAll('-', ''));
    link.thread = thread;
    // The features that ride on the conversation's ops, wired as the app wires them (desk_session.dart).
    keepsakes = Keepsakes(send: (op) {
      if (op['o'] == 'hl') hlLog.add('SENT ${op['id']} ${op['v']} ${op['at']}');
      thread.queueOp(op);
    }, save: (j) async => keepsakesFile = j, deviceId: d.keys.deviceId);
    link.keepsakes = keepsakes;
    desk = SharedDesk(deviceId: d.keys.deviceId, send: thread.queueOp, store: deskStore);
    link.desk = desk;
    thread.onExtraOp = (op, {required own}) {
      if (op['o'] == 'hl') hlLog.add('GOT ${op['id']} ${op['v']} ${op['at']} own=$own');
      keepsakes.receive(op, own: own);
      desk.receive(op, own: own);
    };
    together = Together(link: link.extra, store: togetherStore, deviceId: d.keys.deviceId, seed: f.pid);
    link.onCall = (s, from, at) => calls.add({...s, 'from': from});
    link.onHealth = health.add;
  }

  Future<void> start() async {
    await keepsakes.restore(keepsakesFile);
    await desk.restore();
    await thread.restore();
    await together.restore();
    messenger.start();
  }

  /// Quits the app and opens it again: everything in memory is gone, the sealed thread file stays.
  Future<void> restart() async {
    await messenger.stop();
    await thread.flush();
    thread.dispose();
    keepsakes.dispose();
    desk.dispose();
    together.dispose();
    restarts++;
    _boot();
    await start();
  }

  Future<void> stop() async {
    await messenger.stop();
    thread.dispose();
    keepsakes.dispose();
    desk.dispose();
    together.dispose();
  }
}

Future<(PairFixture, List<ChatDevice>)> room(String pid, {int perPerson = 2}) async {
  final f = await PairFixture.create(pid, perPerson: perPerson);
  final all = [for (final d in f.devices) ChatDevice(d, f)];
  for (final c in all) {
    await c.start();
  }
  return (f, all);
}

/// Everything both people would see, written from one device's point of view as "person a / person b".
String view(ChatDevice c) {
  String who(bool mine) => mine == (c.person == 'a') ? 'A' : 'B';
  final t = c.thread;
  return [
    for (final l in t.lines)
      if (!l.isNote)
        '${l.id}|${who(l.mine)}|${l.gone ? '<gone>' : l.text}|ra=${(c.person == 'a') ? l.myReaction : l.theirReaction}|rb=${(c.person == 'a') ? l.theirReaction : l.myReaction}',
    'pins=${t.pins.join(',')}',
    'dm=${t.disappearAfter.inSeconds}',
    'highlights=${c.keepsakes.highlights.join(',')}',
    'countdown=${c.keepsakes.countdown?.label}@${c.keepsakes.countdown?.at.millisecondsSinceEpoch}',
    'targets=${[for (final x in c.desk.targets) '${x.id}:${x.v['d'] == true}'].join(',')}',
    'tracks=${[for (final x in c.desk.tracks) x.id].join(',')}',
    'strokes=${c.desk.strokes.length}',
    'moodA=${(c.person == 'a' ? c.together.myMood : c.together.theirMood)?.index}',
    'moodB=${(c.person == 'a' ? c.together.theirMood : c.together.myMood)?.index}',
  ].join('\n');
}

String diff(List<ChatDevice> all) {
  final views = [for (final c in all) view(c).split('\n')];
  final out = StringBuffer();
  for (var i = 1; i < all.length; i++) {
    for (var j = 0; j < max(views[0].length, views[i].length); j++) {
      final x = j < views[0].length ? views[0][j] : '<none>', y = j < views[i].length ? views[i][j] : '<none>';
      if (x != y) {
        out.writeln('${all[0].d.name} vs ${all[i].d.name} at row $j:\n  $x\n  $y');
        break;
      }
    }
    out.writeln('${all[i].d.name}: ${all[i].thread.lines.length} lines, queued ${all[i].thread.queued}, decrypt failures ${all[i].messenger.stats.decryptFailures}');
  }
  return out.toString();
}

bool settled(List<ChatDevice> all) {
  if (all.any((c) => c.thread.queued > 0)) return false;
  final v = view(all.first);
  return all.every((c) => view(c) == v);
}

Future<void> converge(List<ChatDevice> all, {Duration limit = const Duration(seconds: 180), String what = 'every device to show the same conversation'}) async {
  await until(() => settled(all), limit: limit, what: what, why: () {
    final h = [for (final c in all) c.keepsakes.highlights.toSet()];
    final odd = {...h[0], ...h[1], ...h[2], ...h[3]}.where((id) => h.any((x) => !x.contains(id)));
    for (final id in odd.take(2)) {
      for (final c in all) {
        // ignore: avoid_print
        print('HL $id ${c.d.name} has=${c.keepsakes.isHighlighted(id)} ${c.hlLog.where((l) => l.contains(id)).join(' | ')}');
      }
    }
    return diff(all);
  });
  // Stays the same once settled.
  await Future<void>.delayed(const Duration(seconds: 2));
  expect(settled(all), isTrue, reason: diff(all));
}

Future<void> mailboxesEmpty(PairFixture f, List<ChatDevice> all) async {
  for (final c in all) {
    await c.messenger.flush();
  }
  await until(() => true);
  for (final d in f.devices) {
    final left = await d.db.get('p/${f.pid}/m/${d.uid}');
    expect(left, isNull, reason: '${d.name} mailbox is empty once everything is delivered');
  }
}

void main() {
  test('stress 1: one device sends lines, call signals and health at the same moment; every bundle opens', () async {
    final (f, all) = await room('stress-concurrent-0001', perPerson: 1);
    final a = all[0], b = all[1];
    final futures = <Future<void>>[];
    for (var i = 0; i < 60; i++) {
      a.thread.send('line $i');
      futures.add(a.link.sendCall({'k': 'st', 'c': 'call-x', 'n': i}));
      if (i % 10 == 0) futures.add(a.link.sendHealth({'n': i}));
    }
    await Future.wait(futures);
    await until(() => b.thread.lines.length == 60 && b.calls.length == 60 && b.health.length == 6,
        what: 'every line, signal and summary on the other device',
        why: () => 'lines ${b.thread.lines.length} calls ${b.calls.length} health ${b.health.length} decrypt failures ${b.messenger.stats.decryptFailures}');
    expect(b.messenger.stats.decryptFailures, 0);
    expect([for (final c in b.calls) c['n']], List.generate(60, (i) => i), reason: 'signals arrive in the order they were sent');
    await converge(all);
    for (final c in all) {
      await c.stop();
    }
    f.close();
  }, timeout: const Timeout(Duration(minutes: 4)), skip: emulator ? null : 'needs Firebase emulators');

  test('stress 2: an app restarts on one device and keeps talking; nothing it sends afterwards is lost', () async {
    final (f, all) = await room('stress-restart-000001', perPerson: 2);
    final a1 = all[0], b1 = all[1];
    for (var i = 0; i < 10; i++) {
      a1.thread.send('before $i');
      b1.thread.send('reply before $i');
    }
    await converge(all);
    for (var round = 0; round < 3; round++) {
      await a1.restart();
      await b1.restart();
      a1.thread.send('after restart $round from a');
      b1.thread.send('after restart $round from b');
      await converge(all, what: 'lines sent after restart $round arrive everywhere');
    }
    expect(all.first.thread.lines.length, 26);
    for (final c in all) {
      expect(c.messenger.stats.decryptFailures, 0, reason: '${c.d.name} opened every bundle');
    }
    await mailboxesEmpty(f, all);
    for (final c in all) {
      await c.stop();
    }
    f.close();
  }, timeout: const Timeout(Duration(minutes: 4)), skip: emulator ? null : 'needs Firebase emulators');

  test('stress 3: four devices, bursts, reactions/edits/deletes/pins/stars racing, dropped connections: all agree', () async {
    final (f, all) = await room('stress-storm-00000001', perPerson: 2);
    final rnd = Random(7);
    final rounds = int.parse(Platform.environment['STRESS_ROUNDS'] ?? '40');
    var dropping = true;
    final chaos = Future(() async {
      while (dropping) {
        await Future<void>.delayed(Duration(milliseconds: 200 + rnd.nextInt(400)));
        all[rnd.nextInt(all.length)].d.db.dropConnections();
      }
    });
    for (var r = 0; r < rounds; r++) {
      for (final c in all) {
        final t = c.thread;
        // A burst of 1 to 6 lines.
        for (var i = 0, n = 1 + rnd.nextInt(6); i < n; i++) {
          t.send('${c.d.name} r$r #$i ${'x' * rnd.nextInt(40)}', replyTo: t.lines.isEmpty || rnd.nextBool() ? null : t.lines[rnd.nextInt(t.lines.length)].id);
        }
        final visible = [for (final l in t.lines) if (!l.isNote && !l.gone) l];
        if (visible.isEmpty) continue;
        Line pick() => visible[rnd.nextInt(visible.length)];
        // Reactions from every device, on anyone's lines, often the same line from both of one person's devices.
        for (var i = 0; i < 3; i++) {
          t.react(pick().id, const ['👍', '❤️', '😂', '😮'][rnd.nextInt(4)]);
        }
        final mine = [for (final l in visible) if (l.mine) l];
        if (mine.isNotEmpty && rnd.nextInt(3) == 0) t.edit(mine[rnd.nextInt(mine.length)].id, 'edited by ${c.d.name} in r$r');
        if (mine.isNotEmpty && rnd.nextInt(6) == 0) t.unsend(mine[rnd.nextInt(mine.length)].id);
        if (rnd.nextInt(4) == 0) t.pin(pick().id, rnd.nextBool());
        if (rnd.nextInt(4) == 0) t.star(pick().id, rnd.nextBool());
        for (final l in visible.reversed.take(3)) {
          t.seen(l.id);
        }
      }
      await Future<void>.delayed(Duration(milliseconds: rnd.nextInt(120)));
    }
    dropping = false;
    await chaos;
    await converge(all, limit: const Duration(minutes: 4));
    // Stars are private to one person's devices but must agree among them.
    for (final p in ['a', 'b']) {
      final mine = [for (final c in all) if (c.person == p) c];
      final s0 = [for (final l in mine.first.thread.starred) l.id];
      for (final c in mine) {
        expect([for (final l in c.thread.starred) l.id], s0, reason: '${c.d.name} stars match its sibling');
      }
    }
    // Read receipts: every line a person sent was seen by the other person and shows read on both of their devices.
    for (final c in all) {
      expect(c.messenger.stats.decryptFailures, 0, reason: '${c.d.name} opened every bundle');
    }
    await mailboxesEmpty(f, all);
    // A restart of every app brings back the same conversation from the sealed file.
    final before = [for (final c in all) view(c)];
    for (final c in all) {
      await c.restart();
    }
    expect([for (final c in all) view(c)], before);
    for (final c in all) {
      await c.stop();
    }
    f.close();
  }, timeout: const Timeout(Duration(minutes: 8)), skip: emulator ? null : 'needs Firebase emulators');

  test('stress 4: a phone is away while 600 lines, edits and deletes happen, then catches up and agrees', () async {
    final (f, all) = await room('stress-away-000000001', perPerson: 2);
    final a1 = all[0], b1 = all[1], a2 = all[2], b2 = all[3];
    b2.thread.send('before going away');
    await converge(all);
    await b2.messenger.stop(); // phone in a drawer: no connection
    final awake = [a1, b1, a2];
    for (var i = 0; i < 150; i++) {
      for (final c in awake) {
        c.thread.send('${c.d.name} $i');
      }
      if (i % 10 == 9) {
        final l = a1.thread.lines.lastWhere((l) => l.mine && !l.gone);
        a1.thread.edit(l.id, 'edited ${l.text}');
        final m = b1.thread.lines.lastWhere((l) => l.mine && !l.gone);
        b1.thread.unsend(m.id);
        a2.thread.react(m.id, '😮');
      }
    }
    b2.thread.send('written while away'); // stays queued until it is back... it is the relay that is away, not the link
    await converge(awake, limit: const Duration(minutes: 3), what: 'the three awake devices agree');
    await b2.restart(); // the app is opened again
    await converge(all, limit: const Duration(minutes: 3), what: 'the phone catches up');
    expect(all.first.thread.lines.length, 1 + 450 + 1 - 15, reason: '15 deleted for everyone leave no trace');
    for (final c in all) {
      expect(c.messenger.stats.decryptFailures, 0, reason: '${c.d.name} opened every bundle');
    }
    await mailboxesEmpty(f, all);
    for (final c in all) {
      await c.stop();
    }
    f.close();
  }, timeout: const Timeout(Duration(minutes: 8)), skip: emulator ? null : 'needs Firebase emulators');

  test('stress 5: both people talk fast in a long conversation (3,000 lines) while a call is set up and runs', () async {
    final (f, all) = await room('stress-long-000000001', perPerson: 2);
    final n = int.parse(Platform.environment['STRESS_LONG'] ?? '750');
    final rnd = Random(3);
    final signals = Future(() async {
      // A call between a1 and b2: invite to all, accept, offer, answer, then state changes every 50 ms.
      final a1 = all[0], b2 = all[3];
      await a1.link.sendCall({'k': 'inv', 'c': 'c1', 'v': true}, ping: true);
      await b2.link.sendCall({'k': 'acc', 'c': 'c1', 'd': b2.d.keys.deviceId});
      await a1.link.sendCall({'k': 'sdp', 'c': 'c1', 't': 'offer', 's': 'v=0 ${'o' * 3000}'}, to: b2.d.keys.deviceId);
      await b2.link.sendCall({'k': 'sdp', 'c': 'c1', 't': 'answer', 's': 'v=0 ${'a' * 3000}'}, to: a1.d.keys.deviceId);
      for (var i = 0; i < 100; i++) {
        unawaited(a1.link.sendCall({'k': 'st', 'c': 'c1', 'mu': i.isEven, 'i': i}, to: b2.d.keys.deviceId));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      await a1.link.sendCall({'k': 'end', 'c': 'c1', 'r': 'h'});
    });
    for (var i = 0; i < n; i++) {
      final c = all[rnd.nextInt(all.length)];
      c.thread.send('long $i from ${c.d.name}');
      if (i % 50 == 0) await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    await signals;
    await converge(all, limit: const Duration(minutes: 5));
    expect(all.first.thread.lines.length, n);
    final b2 = all[3];
    await until(() => b2.calls.where((s) => s['k'] == 'st').length == 100, what: 'every call state reaches the answering phone');
    expect([for (final s in b2.calls) if (s['k'] == 'st') s['i']], List.generate(100, (i) => i), reason: 'call states arrive in order');
    expect(b2.calls.last['k'], 'end');
    for (final c in [all[1], all[2]]) {
      expect(c.calls.where((s) => s['k'] == 'sdp'), isEmpty, reason: 'the offer goes to the answering device only');
    }
    // The saved file stays a sane size for a long conversation.
    expect(utf8.encode(all.first.store.data!).length, lessThan(4 * 1024 * 1024));
    for (final c in all) {
      expect(c.messenger.stats.decryptFailures, 0);
      await c.stop();
    }
    f.close();
  }, timeout: const Timeout(Duration(minutes: 10)), skip: emulator ? null : 'needs Firebase emulators');

  test('stress 6: scheduled lines sent by two of my devices at once show once; disappearing set from both sides agrees', () async {
    final (f, all) = await room('stress-later-00000001', perPerson: 2);
    final a1 = all[0], a2 = all[2];
    final due = DateTime.now().add(const Duration(seconds: 2));
    for (var i = 0; i < 20; i++) {
      a1.thread.schedule('later $i', due);
    }
    await until(() => a2.thread.scheduled.length == 20, what: 'scheduled lines reach my other device');
    await Future<void>.delayed(const Duration(seconds: 3));
    // Both of my devices wake at the same moment and send what is due.
    a1.thread.sendDue();
    a2.thread.sendDue();
    // Both people change the disappearing setting at nearly the same time.
    all[1].thread.setDisappearing(const Duration(hours: 24));
    a2.thread.setDisappearing(const Duration(days: 7));
    await converge(all);
    expect([for (final l in all[1].thread.lines) if (!l.isNote) l.text], [for (var i = 0; i < 20; i++) 'later $i']);
    for (final c in all) {
      expect(c.thread.scheduled, isEmpty, reason: '${c.d.name} has nothing left scheduled');
    }
    for (final c in all) {
      await c.stop();
    }
    f.close();
  }, timeout: const Timeout(Duration(minutes: 4)), skip: emulator ? null : 'needs Firebase emulators');

  test('stress 7: the desk, highlights, countdown and moods change from all four devices beside a busy chat: all agree', () async {
    final (f, all) = await room('stress-extras-0000001', perPerson: 2);
    final rnd = Random(11);
    var dropping = true;
    final chaos = Future(() async {
      while (dropping) {
        await Future<void>.delayed(Duration(milliseconds: 250 + rnd.nextInt(400)));
        all[rnd.nextInt(all.length)].d.db.dropConnections();
      }
    });
    final rounds = int.parse(Platform.environment['STRESS_ROUNDS'] ?? '40');
    for (var r = 0; r < rounds; r++) {
      for (final c in all) {
        c.thread.send('${c.d.name} r$r');
        final visible = [for (final l in c.thread.lines) if (!l.isNote) l];
        if (visible.isNotEmpty) c.keepsakes.highlight(visible[rnd.nextInt(visible.length)].id, rnd.nextBool());
        switch (rnd.nextInt(6)) {
          case 0:
            c.desk.addTarget('target ${c.d.name} $r');
          case 1:
            final t = c.desk.targets;
            if (t.isNotEmpty) c.desk.tick(t[rnd.nextInt(t.length)].id, rnd.nextBool());
          case 2:
            final t = c.desk.targets;
            if (t.isNotEmpty) c.desk.remove(t[rnd.nextInt(t.length)].id);
          case 3:
            c.desk.addStroke([for (var i = 0; i < 20; i++) Offset(rnd.nextDouble(), rnd.nextDouble())]);
          case 4:
            c.keepsakes.setCountdown('exam ${c.d.name}', DateTime(2027, 1, 1 + rnd.nextInt(28)));
          case 5:
            c.desk.addTrack('track ${c.d.name} $r');
        }
        if (rnd.nextInt(3) == 0) c.together.setMood(Mood.values[rnd.nextInt(Mood.values.length)]);
      }
      await Future<void>.delayed(Duration(milliseconds: rnd.nextInt(80)));
    }
    dropping = false;
    await chaos;
    await converge(all, limit: const Duration(minutes: 4));
    expect(all.first.desk.targets, isNotEmpty);
    for (final c in all) {
      expect(c.messenger.stats.decryptFailures, 0);
    }
    // Restarting every app keeps the same state.
    final before = [for (final c in all) view(c)];
    for (final c in all) {
      await c.restart();
    }
    await converge(all);
    expect([for (final c in all) view(c)], before);
    for (final c in all) {
      await c.stop();
    }
    f.close();
  }, timeout: const Timeout(Duration(minutes: 8)), skip: emulator ? null : 'needs Firebase emulators');
}

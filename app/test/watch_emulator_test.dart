// Needs the Firebase emulators (auth + database). Section 14.4: a locked device announces new lines without opening them.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/margin/desk_session.dart';
import 'package:rankwise/practice/desk_card.dart';
import 'package:rankwise/sync/auth.dart';
import 'package:rankwise/sync/firebase_config.dart';
import 'package:rankwise/sync/rtdb.dart';
import 'package:rankwise/sync/watch.dart';
import 'package:rankwise/vault/stores.dart';

final emulator = Platform.environment['FIREBASE_DATABASE_EMULATOR_HOST'] != null;

class MemSecure implements SecureStore {
  final m = <String, Uint8List>{};
  @override
  Future<void> delete(String key) async => m.remove(key);
  @override
  Future<Uint8List?> read(String key) async => m[key];
  @override
  Future<void> write(String key, List<int> value) async => m[key] = Uint8List.fromList(value);
}

Future<void> until(bool Function() ok, {Duration limit = const Duration(seconds: 60), String what = 'condition'}) async {
  final end = DateTime.now().add(limit);
  while (!ok()) {
    if (DateTime.now().isAfter(end)) throw TimeoutException('timed out waiting for $what');
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
}

void main() {
  test('14.4: only a new line from the other person pings a locked device; my reading elsewhere takes it back; '
      'the watch record holds no key to the conversation', () async {
    final tmp = await Directory.systemTemp.createTemp('watch');
    final key = Uint8List.fromList(List.generate(32, (i) => i * 3));
    final stores = <String, MemSecure>{};
    DeskSession make(String name, String platform) => DeskSession(
        dir: Directory('${tmp.path}/$name'), key: key, config: FirebaseConfig.emulator(), deviceName: name, platform: platform,
        secure: stores.putIfAbsent(name, MemSecure.new), cueChoices: const ["Kirchhoff's laws"]);
    final a = make('a', 'macos'), b = make('b', 'macos');
    await a.open();
    await b.open();
    await a.invite();
    await b.join(a.code!);
    await until(() => a.step == DeskStep.ready && b.step == DeskStep.ready && a.thread != null && b.thread != null, what: 'paired');

    // b links a phone of its own.
    final code = await b.linkCode();
    final b2 = make('b2', 'android');
    await b2.open();
    await b2.linkThis(code!);
    await until(() => b2.step == DeskStep.ready && b2.thread != null, what: 'b2 linked');
    // Everyone learns about b2 (members refresh every 30 s; do it now).
    await a.refreshMembers();
    await b.refreshMembers();
    await b.setPingSettings(cue: "Kirchhoff's laws");
    await until(() => b.watch != null, what: 'b watch record');
    // b2 has its notes open but in the background (so it doesn't count as reading right now; see the end of the test).
    b2.foreground(false);

    // b's first Mac pings by default; b's watch record knows a's devices and b2's uid, and holds no conversation key.
    final rec = WatchRecord.decode(await stores['b']!.read(WatchRecord.storeKey))!;
    expect(rec.pingHere, isTrue);
    expect(rec.stay, isFalse, reason: 'no background service, so no running notice, unless turned on');
    expect(WatchRecord.decode(rec.copyWith(stay: true).encode())!.stay, isTrue);
    expect(WatchRecord.decode(rec.encode())!.stay, isFalse);
    expect(rec.cue, "Kirchhoff's laws");
    expect(rec.theirDevices, {a.state!.deviceId});
    final raw = String.fromCharCodes(rec.encode());
    expect(raw.contains(String.fromCharCodes(b.key)), isFalse);
    for (final k in ['seed', 'root', 'entropy', 'agree', 'sign']) {
      expect(raw.contains('"$k"'), isFalse);
    }

    // b locks: its session goes away, only the watch runs.
    b.dispose();
    final auth = FirebaseAuthClient(FirebaseConfig.emulator())..restore(uid: rec.uid, refreshToken: rec.refreshToken);
    final db = Rtdb(FirebaseConfig.emulator(), auth);
    final arrivals = <DateTime>[];
    var readElsewhere = 0;
    // b2's uid may only appear once members refresh; give the watch the current list from the record.
    // The Mac desk card's full stop follows the same watch (persisted mark in a plain map, like Practice settings).
    final settings = <String, String>{};
    DeskTurn newTurn() => DeskTurn(load: () async => settings['deskMark'], save: (m) async => settings['deskMark'] = m);
    final turn = newTurn();
    final w = MailboxWatch(db: db, record: rec.copyWith(ownUids: {b2.state!.uid}), onArrival: arrivals.add, onFresh: turn.fresh, onReadElsewhere: () {
      readElsewhere++;
      turn.clear();
    })..start();
    await until(() => w.started, what: 'watch connected');
    expect(arrivals, isEmpty);

    a.thread!.send('hello there');
    await until(() => arrivals.isNotEmpty, what: 'a ping for a new line');
    await until(() => turn.lit.value, what: 'the desk card turns green');
    await until(() => b2.thread!.lines.length == 1, what: 'b2 receives');

    // A reaction is not a new line: no ping.
    final id = a.thread!.lines.single.id;
    a.thread!.react(id, '👍');
    await Future<void>.delayed(const Duration(seconds: 2));
    expect(arrivals, hasLength(1));
    expect(turn.lit.value, isTrue);

    // b reads on the phone: the read cursor moves and the Mac takes its ping back.
    b2.thread!.seen(b2.thread!.lines.single.id);
    await until(() => readElsewhere > 0, what: 'read on another device');
    await until(() => !turn.lit.value, what: 'the desk card back to coral');

    // Lines from b's own phone never ping b's Mac.
    b2.thread!.send('from my phone');
    await Future<void>.delayed(const Duration(seconds: 2));
    expect(arrivals, hasLength(1));

    expect(turn.lit.value, isFalse, reason: 'my own lines never light the desk card');
    await w.stop();

    // Relaunch: the line read on the phone still waits in this Mac's mailbox, but the card stays coral; a new one lights it.
    final arrivals2 = <DateTime>[];
    final turn2 = newTurn();
    final w2 = MailboxWatch(db: db, record: rec, onArrival: arrivals2.add, onFresh: turn2.fresh, onReadElsewhere: () {})..start();
    await until(() => arrivals2.isNotEmpty, what: 'waiting lines announced at launch');
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(turn2.lit.value, isFalse);
    a.thread!.send('again');
    await until(() => turn2.lit.value, what: 'a new line after relaunch turns it green');
    await w2.stop();

    // With no live stream at all (a stream that died in sleep), the 10-second look still finds a new line.
    final turn3 = newTurn();
    final w3 = MailboxWatch(db: db, record: rec, onArrival: (_) {}, onFresh: turn3.fresh, onReadElsewhere: () {});
    await w3.poll();
    await turn3.clear(); // everything waiting so far is dealt with
    expect(turn3.lit.value, isFalse);
    await w3.poll();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(turn3.lit.value, isFalse, reason: 'nothing new, nothing lit');
    a.thread!.send('third');
    await until(() {
      unawaited(w3.poll());
      return turn3.lit.value;
    }, what: 'a poll alone turns it green');
    await w3.stop();

    // A watch record made before it knew the other person's devices (paired, or they added a device, while this
    // Mac was locked): the watch reads the member list itself, so the card still turns green without opening the app.
    final turn4 = newTurn();
    final w4 = MailboxWatch(db: db, record: rec.copyWith(theirDevices: {}, ownUids: {}), onArrival: (_) {}, onFresh: turn4.fresh, onReadElsewhere: () {})
      ..start();
    await until(() => w4.record.theirDevices.contains(a.state!.deviceId), what: 'their devices learned while locked');
    expect(w4.record.ownUids, contains(b2.state!.uid));
    await turn4.clear();
    a.thread!.send('fourth');
    await until(() => turn4.lit.value, what: 'green on arrival with a stale record');
    // The Android widget's background check sees the same waiting lines, and only newer ones past a mark.
    final waiting = await w4.waitingFromThem();
    expect(waiting, isNotEmpty);
    expect(await w4.waitingFromThem(after: waiting.last.key), isEmpty);
    await w4.stop();

    // Kira, 15 Dec: while I'm writing in the notes on one device, my other devices don't ping. b2 brings its notes
    // to the front: the Mac's watch still turns the card green but stays silent; b2 steps away and pings come back.
    final pid = rec.pid, b2uid = b2.state!.uid;
    Future<Map?> beat() async => await db.get('p/$pid/o/$b2uid') as Map?;
    final arrivals5 = <DateTime>[];
    final fresh5 = <String>[];
    final w5 = MailboxWatch(db: db, record: rec.copyWith(ownUids: {b2uid}), onArrival: arrivals5.add, onFresh: fresh5.addAll, onReadElsewhere: () {})
      ..start();
    await until(() => w5.started, what: 'w5 connected');
    await Future<void>.delayed(const Duration(milliseconds: 500));
    arrivals5.clear();
    fresh5.clear();
    b2.foreground(true);
    final end = DateTime.now().add(const Duration(seconds: 20));
    while ((await beat())?['s'] != 2) {
      if (DateTime.now().isAfter(end)) fail('b2 never reported its notes in front');
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    a.thread!.send('while you read on the phone');
    await until(() => fresh5.isNotEmpty, what: 'the card hears the line');
    await Future<void>.delayed(const Duration(seconds: 2));
    expect(arrivals5, isEmpty, reason: 'notes in front on my phone: the Mac stays silent');
    // A heartbeat older than the window never holds a ping back.
    final t = (await beat())!['t'] as int;
    expect(await w5.activeElsewhere(t), isTrue);
    expect(await w5.activeElsewhere(t + MailboxWatch.activeWindow.inMilliseconds + 1000), isFalse);
    // b2's notes go to the background (or lock): the next line pings again.
    b2.foreground(false);
    final end2 = DateTime.now().add(const Duration(seconds: 20));
    while ((await beat())?['s'] != 1) {
      if (DateTime.now().isAfter(end2)) fail('b2 never reported stepping away');
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    a.thread!.send('and now you are away');
    await until(() => arrivals5.isNotEmpty, what: 'a ping once nobody is reading');
    await w5.stop();
    db.close();
    auth.close();
    a.dispose();
    b2.dispose();
    await tmp.delete(recursive: true);
  }, skip: emulator ? null : 'needs Firebase emulators', timeout: const Timeout(Duration(minutes: 3)));
}

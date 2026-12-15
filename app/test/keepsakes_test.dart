import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/margin/keepsakes.dart';
import 'package:rankwise/margin/thread.dart';
import 'package:rankwise/sync/presence_beat.dart';
import 'package:rankwise/sync/signals.dart';
import 'package:rankwise/ui/drop_watch.dart';

/// A relay with several devices of two people (the stress shape): each push reaches every other device; mine see
/// it through receiveOwn, theirs through the link handler; own-only ops never leave my devices. A device can drop
/// off, and its mailbox holds what arrives until it comes back.
class Hub {
  final List<Dev> devs = [];
  final List<Map<String, Object?>> leaked = [];
  void deliver(Dev from, List<Map<String, Object?>> ops) {
    final copy = [for (final o in jsonDecode(jsonEncode(ops)) as List) (o as Map).cast<String, Object?>()];
    for (final d in devs) {
      if (d == from) continue;
      final own = d.person == from.person;
      final batch = [for (final o in copy) if (own || !Keepsakes.ownOnly.contains(o['o'])) o];
      if (!own) leaked.addAll(batch.where((o) => Keepsakes.ownOnly.contains(o['o'])));
      if (batch.isEmpty) continue;
      if (!d.up) {
        d.inbox.add((own, batch));
        continue;
      }
      scheduleMicrotask(() => d.take(own, batch));
    }
  }
}

class Dev implements Link {
  Dev(this.hub, this.person, String id, DateTime Function() clock) {
    thread = Thread(link: this, clock: clock, deviceId: id);
    ks = Keepsakes(send: thread.queueOp, clock: clock, deviceId: id);
    thread.onExtraOp = (op, {required own}) => ks.receive(op, own: own);
    hub.devs.add(this);
  }
  final Hub hub;
  final String person;
  late final Thread thread;
  late final Keepsakes ks;
  bool up = true;
  final List<(bool, List<Map<String, Object?>>)> inbox = [];
  void Function(List<Map<String, Object?>>)? _h;

  @override
  set onOps(void Function(List<Map<String, Object?>> ops) handler) => _h = handler;
  @override
  Future<void> push(List<Map<String, Object?>> ops) async {
    if (!up) throw StateError('offline');
    hub.deliver(this, ops);
  }

  void take(bool own, List<Map<String, Object?>> batch) => own ? thread.receiveOwn(batch) : _h?.call(batch);

  void reconnect() {
    up = true;
    for (final (own, b) in inbox) {
      take(own, b);
    }
    inbox.clear();
    thread.reconnected();
  }

  void dispose() {
    ks.dispose();
    thread.dispose();
  }
}

void main() {
  late Hub hub;
  late DateTime now;
  late Dev mac, phone, theirPhone, theirMac;
  setUp(() {
    hub = Hub();
    now = DateTime(2026, 12, 15, 14, 0);
    mac = Dev(hub, 'me', 'mac', () => now);
    phone = Dev(hub, 'me', 'phone', () => now);
    theirPhone = Dev(hub, 'them', 'tphone', () => now);
    theirMac = Dev(hub, 'them', 'tmac', () => now);
  });
  tearDown(() {
    for (final d in hub.devs) {
      d.dispose();
    }
  });

  group('study pulse', () {
    testWidgets('a pulse reaches every device of theirs once and mirrors on mine as sent', (tester) async {
      expect(mac.ks.pulse(), isTrue);
      expect(mac.ks.pulse(), isFalse, reason: 'a nervous double tap is one pulse');
      await tester.pump();
      expect(theirPhone.ks.pulsesWaiting, 1);
      expect(theirMac.ks.pulsesWaiting, 1);
      expect(theirPhone.ks.arrived.value, 1);
      expect(phone.ks.pulsesWaiting, 0, reason: 'my own pulse never glows on my phone');
      expect(phone.ks.lastPulseOut, now);
      theirPhone.ks.seenPulses();
      expect(theirPhone.ks.pulsesWaiting, 0);
      now = now.add(const Duration(seconds: 4));
      expect(mac.ks.pulse(), isTrue);
      await tester.pump();
      expect(theirMac.ks.pulsesWaiting, 2);
      expect(mac.ks.pulsesToday(), 2);
    });

    testWidgets('a pulse sent while offline arrives after reconnect, exactly once', (tester) async {
      theirPhone.up = false;
      mac.ks.pulse();
      await tester.pump();
      expect(theirPhone.ks.pulsesWaiting, 0);
      theirPhone.reconnect();
      await tester.pump();
      expect(theirPhone.ks.pulsesWaiting, 1);
      theirPhone.reconnect();
      await tester.pump();
      expect(theirPhone.ks.pulsesWaiting, 1);
    });
  });

  group('highlights and countdown', () {
    testWidgets('highlights sync to all four devices; the later change wins', (tester) async {
      final l = mac.thread.send('the first evening at the library');
      await tester.pump();
      mac.ks.highlight(l.id, true);
      await tester.pump();
      for (final d in hub.devs) {
        expect(d.ks.isHighlighted(l.id), isTrue, reason: d.thread.deviceId);
      }
      now = now.add(const Duration(seconds: 1));
      theirPhone.ks.highlight(l.id, false);
      await tester.pump();
      for (final d in hub.devs) {
        expect(d.ks.isHighlighted(l.id), isFalse, reason: d.thread.deviceId);
      }
    });

    testWidgets('a late, older countdown never overwrites a newer one', (tester) async {
      theirMac.up = false;
      mac.ks.setCountdown('', DateTime(2026, 12, 20));
      await tester.pump();
      now = now.add(const Duration(minutes: 1));
      theirPhone.ks.setCountdown('Mock day', DateTime(2026, 12, 24));
      await tester.pump();
      theirMac.reconnect();
      await tester.pump();
      for (final d in hub.devs) {
        expect(d.ks.countdown?.label, 'Mock day', reason: d.thread.deviceId);
        expect(d.ks.countdown?.daysLeft(now), 9);
      }
      expect(mac.ks.countdown!.daysLeft(DateTime(2026, 12, 24, 23)), 0);
      theirPhone.ks.setCountdown('', null);
      await tester.pump();
      expect(mac.ks.countdown, isNull);
    });
  });

  group('open-when letters', () {
    testWidgets('sealed until the day: the reader has no key, then any of my devices releases it', (tester) async {
      final l = await mac.ks.write(title: 'Open when the mock is over', text: 'Proud of you, whatever the score.', openAt: DateTime(2026, 12, 18, 7));
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      final theirs = theirPhone.ks.letter(l.id)!;
      expect(theirs.title, 'Open when the mock is over');
      expect(theirs.key, isNull);
      expect(theirs.text, isNull);
      expect(hub.leaked, isEmpty, reason: 'the letter key never leaves my devices before the day');
      expect(phone.ks.letter(l.id)!.text, 'Proud of you, whatever the score.', reason: 'my phone holds the key too');
      expect(mac.ks.releaseDue(), 0);

      // The day comes while my Mac is asleep: my phone releases it.
      mac.up = false;
      now = DateTime(2026, 12, 18, 7, 1);
      expect(phone.ks.releaseDue(), 1);
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      expect(theirPhone.ks.letter(l.id)!.text, 'Proud of you, whatever the score.');
      expect(theirMac.ks.letter(l.id)!.text, 'Proud of you, whatever the score.');
      expect(theirPhone.ks.lettersWaiting, 1);
      theirPhone.ks.markRead(l.id);
      expect(theirPhone.ks.lettersWaiting, 0);

      mac.reconnect();
      await tester.pump();
      expect(mac.ks.letter(l.id)!.released, isTrue, reason: 'my phone already released it');
      expect(mac.ks.releaseDue(), 0);
    });

    testWidgets('a key that overtakes its letter still opens it; a wrong key does not', (tester) async {
      final k = Keepsakes(send: (_) {}, clock: () => now);
      final w = Keepsakes(send: (_) {}, clock: () => now);
      final ops = <Map<String, Object?>>[];
      final s = Keepsakes(send: ops.add, clock: () => now);
      await tester.runAsync(() => s.write(title: 't', text: 'inside', openAt: now));
      final lt = ops.firstWhere((o) => o['o'] == 'lt'), ltk = ops.firstWhere((o) => o['o'] == 'ltk');
      k.receive(ltk, own: false);
      k.receive(lt, own: false);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      expect(k.letter(lt['id'] as String)!.text, 'inside');
      w.receive(lt, own: false);
      w.receive({'o': 'ltk', 'id': lt['id'], 'k': base64.encode(List.filled(32, 7))}, own: false);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      expect(w.letter(lt['id'] as String)!.text, isNull);
      for (final x in [k, w, s]) {
        x.dispose();
      }
    });

    testWidgets('taken back before the day: gone on every device, and its key never sent', (tester) async {
      final l = await tester.runAsync(() => mac.ks.write(title: 'later', text: 'x', openAt: DateTime(2027, 1, 1)));
      await tester.pump();
      expect(theirPhone.ks.letter(l!.id), isNotNull);
      mac.ks.tearUp(l.id);
      await tester.pump();
      for (final d in hub.devs) {
        expect(d.ks.letter(l.id), isNull, reason: d.thread.deviceId);
      }
    });

    testWidgets('survives a restart, and a newly linked device of mine gets it from history', (tester) async {
      final l = (await tester.runAsync(() => mac.ks.write(title: 'birthday', text: 'happy birthday', openAt: DateTime(2027, 3, 2))))!;
      mac.ks.setCountdown('Next revision', DateTime(2026, 12, 21));
      final snap = mac.ks.snapshot();
      final again = Keepsakes(send: (_) {}, clock: () => now);
      await tester.runAsync(() => again.restore(snap));
      expect(again.letter(l.id)!.text, 'happy birthday');
      expect(again.countdown!.label, 'Next revision');
      final fresh = Keepsakes(send: (_) {}, clock: () => now);
      await tester.runAsync(() => fresh.merge(mac.ks.history()));
      expect(fresh.letter(l.id)!.mine, isTrue);
      expect(fresh.letter(l.id)!.text, 'happy birthday');
      again.dispose();
      fresh.dispose();
    });
  });

  group('presence lamp', () {
    test('lit by their devices only; stale beats go dark; offline at stop', () async {
      var t = DateTime(2026, 12, 15, 14);
      final writes = <int>[];
      Map<String, Object?> nodes = {};
      final b = PresenceBeat(
        myUid: 'u-mac',
        isMine: (u) => u == 'u-phone',
        write: (s) async {
          writes.add(s);
          nodes['u-mac'] = {'s': s, 't': t.millisecondsSinceEpoch};
        },
        read: () async => nodes,
        clock: () => t,
        beatEvery: const Duration(hours: 1),
        lookEvery: const Duration(hours: 1),
      );
      nodes['u-phone'] = {'s': 2, 't': t.millisecondsSinceEpoch};
      await b.start();
      expect(b.theirs.value, Presence.offline, reason: 'my own phone never lights the lamp');
      nodes['u-them'] = {'s': 2, 't': t.millisecondsSinceEpoch};
      await b.look();
      expect(b.theirs.value, Presence.inChat);
      nodes['u-them2'] = {'s': 1, 't': t.millisecondsSinceEpoch};
      await b.look();
      expect(b.theirs.value, Presence.inChat, reason: 'highest across their devices');
      t = t.add(const Duration(seconds: 61));
      await b.look();
      expect(b.theirs.value, Presence.offline, reason: 'no beat for 60 s reads as gone');
      b.set(Presence.online);
      b.set(Presence.online);
      await Future<void>.delayed(Duration.zero);
      expect(writes, [2, 1], reason: 'written only on change');
      await b.stop();
      expect(writes.last, 0);
      b.dispose();
    });

    test('a Mac with a wrong clock still reads fresh beats as fresh', () async {
      final server = DateTime(2026, 12, 15, 14);
      final local = server.add(const Duration(minutes: 5)); // this Mac runs 5 minutes fast
      final nodes = <String, Object?>{'u-them': {'s': 2, 't': server.millisecondsSinceEpoch}};
      final b = PresenceBeat(
        myUid: 'me',
        isMine: (_) => false,
        write: (s) async => nodes['me'] = {'s': s, 't': server.millisecondsSinceEpoch},
        read: () async => nodes,
        clock: () => local,
        beatEvery: const Duration(hours: 1),
        lookEvery: const Duration(hours: 1),
      );
      await b.start();
      expect(b.theirs.value, Presence.inChat);
      await b.stop();
      b.dispose();
    });
  });

  group('panic switch', () {
    test('a shake needs three hard jolts close together; walking and setting the phone down do not count', () {
      final s = ShakeDetector();
      final t0 = DateTime(2026);
      // Walking: ~1.3 g bumps.
      for (var i = 0; i < 40; i++) {
        expect(s.add(0, 12.5, 3, t0.add(Duration(milliseconds: 100 * i))), isFalse);
      }
      // A phone put down hard: one spike.
      expect(s.add(0, 30, 0, t0.add(const Duration(seconds: 5))), isFalse);
      // Two jolts far apart.
      expect(s.add(30, 0, 0, t0.add(const Duration(seconds: 8))), isFalse);
      // A real shake.
      final t1 = t0.add(const Duration(seconds: 20));
      expect(s.add(28, 0, 0, t1), isFalse);
      expect(s.add(27, 0, 0, t1.add(const Duration(milliseconds: 30))), isFalse, reason: 'the same jolt');
      expect(s.add(-29, 0, 0, t1.add(const Duration(milliseconds: 180))), isFalse);
      expect(s.add(30, 0, 0, t1.add(const Duration(milliseconds: 360))), isTrue);
    });

    test('volume-down twice within half a second', () {
      final d = DoublePress();
      final t = DateTime(2026);
      expect(d.press(t), isFalse);
      expect(d.press(t.add(const Duration(milliseconds: 700))), isFalse);
      expect(d.press(t.add(const Duration(milliseconds: 1100))), isTrue);
      expect(d.press(t.add(const Duration(milliseconds: 1300))), isFalse, reason: 'starts again after firing');
    });

    testWidgets('Mac: drops the moment the screen is shared, once; nothing runs after stop', (tester) async {
      var shared = false, drops = 0, checks = 0;
      final w = DropWatch(onDrop: () => drops++, shareCheck: () async {
        checks++;
        return shared;
      }, mac: true, android: false);
      w.start();
      await tester.pump(const Duration(milliseconds: 900));
      expect(drops, 0);
      shared = true;
      await tester.pump(const Duration(milliseconds: 900));
      expect(drops, 1);
      await tester.pump(const Duration(seconds: 3));
      expect(drops, 1);
      w.stop();
      final c = checks;
      await tester.pump(const Duration(seconds: 3));
      expect(checks, c);
    });

    testWidgets('Android: volume-down twice drops', (tester) async {
      var drops = 0;
      final w = DropWatch(onDrop: () => drops++, accel: const Stream.empty(), mac: false, android: true)..start();
      await simulateKeyDownEvent(LogicalKeyboardKey.audioVolumeDown);
      await simulateKeyUpEvent(LogicalKeyboardKey.audioVolumeDown);
      expect(drops, 0);
      await simulateKeyDownEvent(LogicalKeyboardKey.audioVolumeDown);
      await simulateKeyUpEvent(LogicalKeyboardKey.audioVolumeDown);
      expect(drops, 1);
      w.stop();
    });
  });
}

import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/health/health.dart';
import 'package:rankwise/margin/call.dart';

class FakeMedia implements CallMedia {
  final _up = StreamController<bool>.broadcast();
  bool disposed = false, muted = false, camera = false, screen = false;
  bool? offeredVideo, answeredVideo;
  bool allowScreen = true;

  @override
  Stream<bool> get connected => _up.stream;
  void up(bool v) => _up.add(v);

  @override
  Future<String> offer({required bool video}) async {
    offeredVideo = video;
    camera = video;
    return 'OFFER';
  }

  @override
  Future<String> answer(String offer, {required bool video}) async {
    expect(offer, 'OFFER');
    answeredVideo = video;
    camera = video;
    scheduleMicrotask(() => up(true));
    return 'ANSWER';
  }

  @override
  Future<void> accept(String answer) async {
    expect(answer, 'ANSWER');
    scheduleMicrotask(() => up(true));
  }

  @override
  Future<void> setMuted(bool m) async => muted = m;
  @override
  Future<bool> setCamera(bool on) async => camera = on;
  @override
  Future<void> switchCamera() async {}
  @override
  Future<void> setSpeaker(bool on) async {}
  @override
  Future<bool> startScreen(Object? source) async => screen = allowScreen;
  @override
  Future<void> stopScreen() async => screen = false;
  @override
  Future<void> dispose() async => disposed = true;
}

/// Two people: A has devices a1 and a2, B has b1 and b2. Every signal goes through a queue like the mailbox.
class Net {
  Net(this.now) {
    for (final d in ['a1', 'a2', 'b1', 'b2']) {
      final own = d.startsWith('a') ? {'a1', 'a2'} : {'b1', 'b2'};
      s[d] = CallSession(
        deviceId: d,
        ownDevices: () => own,
        clock: () => now(),
        health: health[d] = Health(deviceId: d, platform: 'macos', version: '1', clock: () => now()),
        media: () => media[d] = FakeMedia(),
        send: (signal, {to, ping = false}) async {
          sent.add((from: d, to: to, k: signal['k'] as String, ping: ping));
          for (final r in s.keys) {
            if (r == d || (to != null && r != to)) continue;
            scheduleMicrotask(() => s[r]!.receive(signal, from: d, sentAt: now()));
          }
        },
      );
    }
  }
  final DateTime Function() now;
  final Map<String, CallSession> s = {};
  final Map<String, FakeMedia> media = {};
  final Map<String, Health> health = {};
  final List<({String from, String? to, String k, bool ping})> sent = [];
}

void main() {
  test('a voice call rings only the other person, the first answer wins and the call goes live', () {
    fakeAsync((fa) {
      final net = Net(() => DateTime(2026, 12, 15).add(fa.elapsed));
      final summaries = <CallEnd>[];
      net.s['a1']!.onSummary = (x) => summaries.add(x.how);
      net.s['a1']!.start(video: false);
      fa.flushMicrotasks();
      expect(net.s['b1']!.phase, CallPhase.incoming);
      expect(net.s['b2']!.phase, CallPhase.incoming);
      expect(net.s['a2']!.phase, CallPhase.idle, reason: 'my own other device never rings');
      expect(net.sent.first.ping, isTrue, reason: 'the invite pings locked phones (14.4)');

      net.s['b2']!.answer();
      fa.flushMicrotasks();
      expect(net.s['b1']!.phase, CallPhase.ended);
      expect(net.s['b1']!.ended, CallEnd.answeredElsewhere);
      expect(net.s['a1']!.phase, CallPhase.live);
      expect(net.s['b2']!.phase, CallPhase.live);
      expect(net.s['a1']!.peer, 'b2');
      expect(net.s['b2']!.peer, 'a1');
      expect(net.media['a1']!.offeredVideo, isFalse);
      expect(net.media.containsKey('b1'), isFalse, reason: 'a device that lost the race opens no camera or mic');
      expect(net.health['a1']!.parts[Part.calls]?.level, Level.green);

      fa.elapse(const Duration(minutes: 1));
      net.s['b2']!.hangUp();
      fa.flushMicrotasks();
      expect(net.s['a1']!.ended, CallEnd.theyHungUp);
      expect(net.media['a1']!.disposed, isTrue);
      expect(net.media['b2']!.disposed, isTrue);
      expect(summaries, [CallEnd.theyHungUp]);
      fa.elapse(const Duration(seconds: 2));
      expect(net.s['a1']!.phase, CallPhase.idle);
    });
  });

  test('a video call can be answered with voice only, and sharing a screen tells the other side', () {
    fakeAsync((fa) {
      final net = Net(() => DateTime(2026, 12, 15).add(fa.elapsed));
      net.s['a1']!.start(video: true);
      fa.flushMicrotasks();
      expect(net.s['b1']!.video, isTrue);
      net.s['b1']!.answer(withVideo: false);
      fa.flushMicrotasks();
      expect(net.media['b1']!.answeredVideo, isFalse);
      expect(net.s['a1']!.theirCamera, isFalse);
      expect(net.s['b1']!.theirCamera, isTrue);

      net.s['b1']!.startScreen();
      fa.flushMicrotasks();
      expect(net.media['b1']!.screen, isTrue);
      expect(net.s['a1']!.theirSharing, isTrue);
      net.s['b1']!.stopScreen();
      fa.flushMicrotasks();
      expect(net.s['a1']!.theirSharing, isFalse);

      net.s['a1']!.toggleMute();
      fa.flushMicrotasks();
      expect(net.media['a1']!.muted, isTrue);
      expect(net.s['b1']!.theirMuted, isTrue);
    });
  });

  test('a cancelled screen picker changes nothing', () {
    fakeAsync((fa) {
      final net = Net(() => DateTime(2026, 12, 15).add(fa.elapsed));
      net.s['a1']!.start(video: false);
      fa.flushMicrotasks();
      net.s['b1']!.answer();
      fa.flushMicrotasks();
      net.media['a1']!.allowScreen = false;
      bool? ok;
      net.s['a1']!.startScreen().then((v) => ok = v);
      fa.flushMicrotasks();
      expect(ok, isFalse);
      expect(net.s['a1']!.sharing, isFalse);
      expect(net.s['b1']!.theirSharing, isFalse);
    });
  });

  test('declining on one phone stops every device ringing and tells the caller', () {
    fakeAsync((fa) {
      final net = Net(() => DateTime(2026, 12, 15).add(fa.elapsed));
      net.s['a1']!.start(video: true);
      fa.flushMicrotasks();
      net.s['b1']!.decline();
      fa.flushMicrotasks();
      expect(net.s['a1']!.ended, CallEnd.theyDeclined);
      expect(net.s['b2']!.ended, CallEnd.answeredElsewhere);
      expect(net.s['b1']!.ended, CallEnd.declined);
    });
  });

  test('an unanswered call rings out after 45 s on both sides', () {
    fakeAsync((fa) {
      final net = Net(() => DateTime(2026, 12, 15).add(fa.elapsed));
      net.s['a1']!.start(video: false);
      fa.flushMicrotasks();
      fa.elapse(const Duration(seconds: 46));
      expect(net.s['a1']!.ended, CallEnd.missed);
      expect(net.s['b1']!.ended, CallEnd.missed);
      expect(net.s['b2']!.ended, CallEnd.missed);
    });
  });

  test('the caller hanging up while it rings is a missed call there', () {
    fakeAsync((fa) {
      final net = Net(() => DateTime(2026, 12, 15).add(fa.elapsed));
      net.s['a1']!.start(video: false);
      fa.flushMicrotasks();
      net.s['a1']!.hangUp();
      fa.flushMicrotasks();
      expect(net.s['b1']!.ended, CallEnd.missed);
      expect(net.s['b2']!.ended, CallEnd.missed);
    });
  });

  test('test_CAL010_callThatNeverConnectsFailsAndReports', () {
    fakeAsync((fa) {
      final net = Net(() => DateTime(2026, 12, 15).add(fa.elapsed));
      net.s['a1']!.start(video: false);
      fa.flushMicrotasks();
      net.s['b1']!.answer();
      fa.flushMicrotasks();
      net.media['a1']!.up(false); // ICE failed for good
      fa.flushMicrotasks();
      expect(net.s['a1']!.ended, CallEnd.failed);
      expect(net.s['b1']!.ended, CallEnd.failed);
      expect(net.health['a1']!.events.last.code, 'CAL-010');
    });
  });

  test('a call that stays in connecting gives up after 25 s', () {
    fakeAsync((fa) {
      DateTime now() => DateTime(2026, 12, 15).add(fa.elapsed);
      final a = CallSession(
        deviceId: 'a1',
        ownDevices: () => {'a1'},
        clock: now,
        media: FakeMedia.new,
        send: (s, {to, ping = false}) async {},
      );
      a.receive({'k': 'inv', 'c': 'x', 'v': false}, from: 'b1', sentAt: now());
      fa.flushMicrotasks();
      a.answer();
      fa.elapse(const Duration(seconds: 26));
      expect(a.ended, CallEnd.failed);
    });
  });

  test('an invite that waited in the mailbox for minutes does not ring', () {
    fakeAsync((fa) {
      final now = DateTime(2026, 12, 15, 10);
      final a = CallSession(deviceId: 'a1', ownDevices: () => {'a1'}, clock: () => now, media: FakeMedia.new, send: (s, {to, ping = false}) async {});
      a.receive({'k': 'inv', 'c': 'x', 'v': true}, from: 'b1', sentAt: now.subtract(const Duration(minutes: 3)));
      fa.flushMicrotasks();
      expect(a.phase, CallPhase.idle);
    });
  });

  test('both pressing call at once ends in one call, not two', () {
    fakeAsync((fa) {
      final net = Net(() => DateTime(2026, 12, 15).add(fa.elapsed));
      net.s['a1']!.start(video: false);
      net.s['b1']!.start(video: false);
      fa.flushMicrotasks();
      fa.flushMicrotasks();
      expect(net.s['a1']!.phase, CallPhase.live);
      expect(net.s['b1']!.phase, CallPhase.live);
      expect(net.s['a1']!.callId, net.s['b1']!.callId);
    });
  });

  test('quick hide drops the call at once', () {
    fakeAsync((fa) {
      final net = Net(() => DateTime(2026, 12, 15).add(fa.elapsed));
      net.s['a1']!.start(video: false);
      fa.flushMicrotasks();
      net.s['b1']!.answer();
      fa.flushMicrotasks();
      net.s['b1']!.dropNow();
      expect(net.s['b1']!.phase, CallPhase.ended);
      expect(net.media['b1']!.disposed, isTrue);
      fa.flushMicrotasks();
      expect(net.s['a1']!.ended, CallEnd.theyHungUp);
    });
  });
}

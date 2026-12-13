import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/sync/signals.dart';

void main() {
  group('receipt cursors', () {
    test('many marks inside 2 s collapse into one write that carries the highest cursor', () async {
      final out = <Map<String, Object?>>[];
      final w = CursorWriter(write: (m) async => out.add(m));
      var t = DateTime(2026, 12, 13, 9);
      for (var i = 1; i <= 500; i++) {
        w.markDelivered('devA', i);
        if (i % 50 == 0) await w.flushIfDue(t = t.add(const Duration(milliseconds: 100)));
      }
      expect(out.length, 1);
      expect(((out.first['snd'] as Map)['devA'] as Map)['d'], 50);
      await w.flushIfDue(t.add(const Duration(seconds: 3)));
      expect(out.length, 2);
      expect(((out.last['snd'] as Map)['devA'] as Map)['d'], 500);
    });
    test('cursors never move backwards, unchanged state writes nothing', () async {
      var n = 0;
      final w = CursorWriter(write: (m) async => n++);
      w.markRead('s', 10);
      await w.flushIfDue(DateTime(2026));
      w.markRead('s', 4);
      expect(await w.flushIfDue(DateTime(2026, 1, 1, 0, 1)), isFalse);
      expect(n, 1);
    });
  });

  group('presence (11.13)', () {
    final now = DateTime(2026, 12, 13, 21, 41);
    DevicePresence d(Presence s, int secAgo, {int? typingSecAgo}) => DevicePresence(state: s, at: now.subtract(Duration(seconds: secAgo)), typingAt: typingSecAgo == null ? null : now.subtract(Duration(seconds: typingSecAgo)));
    test('highest state across devices wins; stale heartbeats are offline', () {
      expect(PresenceModel.effective([d(Presence.online, 5), d(Presence.inChat, 5)], now), Presence.inChat);
      expect(PresenceModel.effective([d(Presence.inChat, 61)], now), Presence.offline);
      expect(PresenceModel.effective([d(Presence.inChat, 59)], now), Presence.inChat);
      expect(PresenceModel.effective([], now), Presence.offline);
    });
    test('typing for 6 s after the last heartbeat, never sticks', () {
      expect(PresenceModel.effective([d(Presence.inChat, 3, typingSecAgo: 5)], now), Presence.typing);
      expect(PresenceModel.effective([d(Presence.inChat, 3, typingSecAgo: 7)], now), Presence.inChat);
    });
    test('subtitles match the spec wording', () {
      expect(PresenceModel.subtitle(Presence.typing, null, now), 'typing…');
      expect(PresenceModel.subtitle(Presence.inChat, null, now), 'in chat');
      expect(PresenceModel.subtitle(Presence.online, null, now), 'online');
      expect(PresenceModel.subtitle(Presence.offline, DateTime(2026, 12, 13, 9, 41), now), 'last seen today at 9:41 am');
      expect(PresenceModel.subtitle(Presence.offline, DateTime(2026, 12, 12, 23, 2), now), 'last seen yesterday at 11:02 pm');
      expect(PresenceModel.subtitle(Presence.offline, DateTime(2026, 11, 12, 20, 15), now), 'last seen 12 Nov at 8:15 pm');
      expect(PresenceModel.subtitle(Presence.offline, DateTime(2026, 12, 13, 0, 5), now), 'last seen today at 12:05 am');
    });
  });

  group('typing heartbeat (9.5)', () {
    test('at most one write per 3 s while typing, stops after 5 s of silence, and on demand', () async {
      final log = <bool>[];
      final t = TypingSender(write: (v) async => log.add(v));
      var now = DateTime(2026, 12, 13, 9);
      for (var i = 0; i < 20; i++) {
        await t.keystroke(now = now.add(const Duration(milliseconds: 500))); // 10 s of typing
      }
      expect(log.where((x) => x).length, inInclusiveRange(3, 4));
      await t.tick(now.add(const Duration(seconds: 6)));
      expect(log.last, isFalse);
      final before = log.length;
      await t.stop();
      expect(log.length, before);
    });
  });

  group('usage meter and saver mode (9.8)', () {
    test('levels at 80, 95 and 98 percent including the 10% margin', () {
      final m = UsageMeter(limitBytes: 1000, margin: 0.10);
      expect(m.level(700), SaverLevel.normal);   // 770
      expect(m.level(730), SaverLevel.saver);    // 803
      expect(m.level(870), SaverLevel.textOnly); // 957
      expect(m.level(900), SaverLevel.lockdown); // 990
      expect(m.level(0), SaverLevel.normal);
    });
    test('policy limits relay traffic but never the wipe', () {
      expect(const SaverPolicy(SaverLevel.saver).maxRelayPhotoBytes, 150 * 1024);
      expect(const SaverPolicy(SaverLevel.saver).typingOverRelay, isFalse);
      expect(const SaverPolicy(SaverLevel.saver).receiptInterval, const Duration(seconds: 10));
      expect(const SaverPolicy(SaverLevel.textOnly).maxRelayPhotoBytes, 0);
      expect(const SaverPolicy(SaverLevel.textOnly).textOverRelay, isTrue);
      expect(const SaverPolicy(SaverLevel.lockdown).textOverRelay, isFalse);
      for (final l in SaverLevel.values) {
        expect(SaverPolicy(l).pairingAndWipeOverRelay, isTrue);
      }
    });
    test('month resets on the 1st in Pacific time, across daylight saving', () {
      expect(UsageMeter.monthKey(DateTime.utc(2026, 12, 1, 7, 59)), '2026-11');   // 23:59 PST on 30 Nov
      expect(UsageMeter.monthKey(DateTime.utc(2026, 12, 1, 8, 0)), '2026-12');    // 00:00 PST on 1 Dec
      expect(UsageMeter.monthKey(DateTime.utc(2026, 7, 1, 6, 59)), '2026-06');    // 23:59 PDT on 30 Jun
      expect(UsageMeter.monthKey(DateTime.utc(2026, 7, 1, 7, 0)), '2026-07');
      expect(UsageMeter.pacificOffsetHours(DateTime.utc(2026, 3, 8, 9, 59)), -8); // before 2nd Sunday of March switch
      expect(UsageMeter.pacificOffsetHours(DateTime.utc(2026, 3, 8, 10, 0)), -7);
      expect(UsageMeter.pacificOffsetHours(DateTime.utc(2026, 11, 1, 8, 59)), -7);
      expect(UsageMeter.pacificOffsetHours(DateTime.utc(2026, 11, 1, 9, 0)), -8);
    });
  });
}

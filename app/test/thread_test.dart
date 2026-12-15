import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/margin/text_shape.dart';
import 'package:rankwise/margin/thread.dart';
import 'package:rankwise/margin/sealed_store.dart';
import 'dart:io';
import 'dart:typed_data';

/// Two people, back to back over a loopback relay, on one fake clock.
class Pair {
  Pair() {
    final (la, lb) = LoopLink.pair();
    a = la;
    b = lb;
    me = Thread(link: a, clock: () => now, deviceId: 'me', store: meStore);
    them = Thread(link: b, clock: () => now, deviceId: 'them');
  }
  DateTime now = DateTime(2026, 12, 13, 21, 0);
  late LoopLink a, b;
  final meStore = MemoryThreadStore();
  late Thread me, them;
  void dispose() {
    me.dispose();
    them.dispose();
  }
}

void main() {
  group('ticks (11.4)', () {
    testWidgets('pending → sent → delivered → read, read only after being seen and batched within 1 s', (tester) async {
      final p = Pair();
      final l = p.me.send('hi');
      expect(l.state, LineState.pending);
      await tester.pump();
      expect(l.state, LineState.delivered, reason: 'relay ack, then the receipt from their store');
      expect(p.them.lines.single.text, 'hi');
      p.them.seen(p.them.lines.single.id);
      await tester.pump(const Duration(milliseconds: 500));
      expect(l.state, LineState.delivered, reason: 'read receipts are batched');
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      expect(l.state, LineState.read);
      expect(l.readAt, isNotNull);
      p.dispose();
    });

    testWidgets('the other side offline: stays at Sent until their device drains its mailbox', (tester) async {
      final p = Pair();
      p.a.peerUp = false;
      final l = p.me.send('are you there');
      await tester.pump();
      expect(l.state, LineState.sent);
      p.a.peerUp = true;
      p.a.releaseHeld();
      await tester.pump();
      expect(l.state, LineState.delivered);
      p.dispose();
    });

    testWidgets('read receipts off is reciprocal: none sent, theirs not shown', (tester) async {
      final p = Pair();
      p.them.readReceipts = false;
      final l = p.me.send('x');
      await tester.pump();
      p.them.seen(p.them.lines.single.id);
      await tester.pump(const Duration(seconds: 2));
      expect(l.state, LineState.delivered);
      p.me.readReceipts = false;
      p.them.readReceipts = true;
      final r = p.them.send('y');
      await tester.pump();
      p.me.seen(p.me.lines.last.id);
      await tester.pump(const Duration(seconds: 2));
      expect(r.state, LineState.delivered);
      p.dispose();
    });
  });

  group('offline queue (11.9)', () {
    testWidgets('20 sent offline arrive in order after reconnecting, no duplicates, ticks advance', (tester) async {
      final p = Pair();
      p.a.up = false;
      p.me.online = false;
      final sent = [for (var i = 0; i < 20; i++) p.me.send('n$i')];
      await tester.pump(const Duration(seconds: 3));
      expect(sent.every((l) => l.state == LineState.pending), isTrue);
      p.a.up = true;
      p.me.reconnected();
      await tester.pump();
      await tester.pump();
      expect(p.them.lines.map((l) => l.text), [for (var i = 0; i < 20; i++) 'n$i']);
      expect(sent.every((l) => l.state == LineState.delivered), isTrue);
      expect(p.me.queued, 0);
      p.dispose();
    });

    testWidgets('a batch delivered twice is applied once (idempotent by op id)', (tester) async {
      final p = Pair();
      final ops = <List<Map<String, Object?>>>[];
      p.b.onOps = (o) {
        ops.add(o);
      };
      p.me.send('once');
      await tester.pump();
      // Feed the same captured batch twice straight into a fresh thread.
      final fresh = Thread(link: _Capture(), deviceId: 'y');
      (fresh.link as _Capture).deliver(ops.single);
      (fresh.link as _Capture).deliver(ops.single);
      expect(fresh.lines, hasLength(1));
      fresh.dispose();
      p.dispose();
    });

    testWidgets('backoff 1, 2, 4, 8, 16, 30 s; gives up after 24 h; retry sends it', (tester) async {
      final p = Pair();
      final cap = _Capture()..fail = true;
      final t = Thread(link: cap, clock: () => p.now, deviceId: 'z');
      final l = t.send('later');
      await tester.pump();
      expect(cap.attempts, 1);
      var lag = Duration.zero; // how far past the last retry the clock already is
      for (final s in [1, 2, 4, 8, 16, 30, 30]) {
        await tester.pump(Duration(seconds: s) - const Duration(milliseconds: 10) - lag);
        lag = const Duration(milliseconds: 10);
        final before = cap.attempts;
        await tester.pump(const Duration(milliseconds: 20));
        expect(cap.attempts, before + 1, reason: 'retry after $s s');
      }
      expect(l.state, LineState.pending);
      p.now = p.now.add(const Duration(hours: 24));
      await tester.pump(const Duration(seconds: 31));
      expect(l.state, LineState.failed);
      expect(t.queued, 0);
      cap.fail = false;
      t.retry(l.id);
      await tester.pump();
      expect(l.state, LineState.sent);
      t.dispose();
      p.dispose();
    });
  });

  group('edit, delete, react (11.11, 11.14)', () {
    testWidgets('edit within 15 minutes only; the other side updates in place', (tester) async {
      final p = Pair();
      final l = p.me.send('helo');
      await tester.pump();
      p.now = p.now.add(const Duration(minutes: 14, seconds: 59));
      expect(p.me.lastEditable(), l);
      expect(p.me.edit(l.id, 'hello'), isTrue);
      await tester.pump();
      expect(p.them.lines.single.text, 'hello');
      expect(p.them.lines.single.editedAt, isNotNull);
      p.now = p.now.add(const Duration(seconds: 2));
      expect(p.me.canEdit(l), isFalse);
      expect(p.me.lastEditable(), isNull);
      expect(p.me.edit(l.id, 'nope'), isFalse);
      p.dispose();
    });

    testWidgets('delete for everyone erases the line on both sides with no trace, even while they were away', (tester) async {
      final p = Pair();
      final keep = p.me.send('before');
      final l = p.me.send('oops', replyTo: null);
      await tester.pump();
      final reply = p.them.send('what?', replyTo: l.id);
      await tester.pump();
      p.a.peerUp = false;
      expect(p.me.unsend(l.id), isTrue);
      expect(p.me.lines.map((x) => x.text), ['before', 'what?'], reason: 'no placeholder on my side');
      await tester.pump();
      expect(p.them.lines.map((x) => x.text), ['before', 'oops', 'what?']);
      p.a.peerUp = true;
      p.a.releaseHeld();
      await tester.pump();
      expect(p.them.lines.map((x) => x.text), ['before', 'what?'], reason: 'no placeholder on their side');
      expect(p.them.byId(l.id), isNull);
      expect(p.them.wasErased(l.id), isTrue);
      expect(p.me.byId(reply.id)!.replyTo, l.id);
      expect(p.me.wasErased(l.id), isTrue, reason: 'the quote of it shows nothing');
      expect(p.them.search('oops'), isEmpty);
      // It stays gone after a restart, and its words are not kept.
      final again = Thread(link: LoopLink(), store: MemoryThreadStore()..data = p.them.snapshot());
      await again.restore();
      expect(again.lines.map((x) => x.text), ['before', 'what?']);
      expect(p.them.snapshot().contains('oops'), isFalse);
      again.dispose();
      // Any line of mine can be erased, however old.
      p.now = p.now.add(const Duration(days: 40));
      expect(p.me.unsend(keep.id), isTrue);
      await tester.pump();
      expect(p.them.lines.map((x) => x.text), ['what?']);
      // Theirs can't be erased by me.
      expect(p.me.unsend(reply.id), isFalse);
      p.dispose();
    });

    testWidgets('a delete that overtakes its line, or a history from another device, never brings the line back', (tester) async {
      final p = Pair();
      final l = p.me.send('late');
      final op = {'o': 't', 'id': l.id, 'at': l.at.millisecondsSinceEpoch, 'x': 'late', 'u': 'x1'};
      await tester.pump();
      final (x, y) = LoopLink.pair();
      final fresh = Thread(link: y, store: MemoryThreadStore());
      // The delete arrives first, then the line.
      await x.push([
        {'o': 'd', 'id': l.id, 'u': 'x0'},
      ]);
      await tester.pump();
      await x.push([op]);
      await tester.pump();
      expect(fresh.lines, isEmpty);
      // A history from one of my devices that still had it as a placeholder adds nothing.
      p.me.unsend(l.id);
      await tester.pump();
      final mine = Thread(link: LoopLink(), store: MemoryThreadStore());
      mine.mergeSnapshot(p.me.history());
      expect(mine.lines, isEmpty);
      expect(mine.wasErased(l.id), isTrue);
      fresh.dispose();
      mine.dispose();
      p.dispose();
    });

    testWidgets('delete for me hides locally and undo restores it', (tester) async {
      final p = Pair();
      final l = p.me.send('local');
      await tester.pump();
      p.me.hide(l.id);
      expect(p.me.lines, isEmpty);
      expect(p.them.lines, hasLength(1));
      p.me.unhide(l.id);
      expect(p.me.lines, hasLength(1));
      p.dispose();
    });

    testWidgets('one reaction per person; same again removes; reactions to deleted lines are dropped', (tester) async {
      final p = Pair();
      final l = p.me.send('cute');
      await tester.pump();
      final theirs = p.them.lines.single;
      p.them.react(theirs.id, '❤️');
      p.them.react(theirs.id, '😂');
      await tester.pump();
      expect(l.theirReaction, '😂');
      expect(p.me.takeReactionNotice(), l.id);
      p.them.react(theirs.id, '😂');
      await tester.pump();
      expect(l.theirReaction, isNull);
      // Rapid double toggling never leaves two.
      for (var i = 0; i < 7; i++) {
        p.them.react(theirs.id, '❤️');
      }
      await tester.pump();
      expect(l.theirReaction, '❤️');
      p.me.unsend(l.id);
      await tester.pump();
      p.them.react(theirs.id, '👍');
      await tester.pump();
      expect(theirs.theirReaction, isNull);
      expect(theirs.myReaction, isNull);
      p.dispose();
    });
  });

  group('drafts and restore (11.8)', () {
    testWidgets('a draft and the outbox survive a relaunch', (tester) async {
      final p = Pair();
      p.a.up = false;
      p.me.online = false;
      p.me.send('queued');
      p.me.setDraft('half a thou');
      await tester.pump(const Duration(milliseconds: 400));
      expect(p.meStore.data, isNotNull);
      final again = Thread(link: p.a, store: p.meStore, clock: () => p.now, deviceId: 'me');
      await again.restore();
      expect(again.draft, 'half a thou');
      expect(again.lines.single.text, 'queued');
      expect(again.queued, 1);
      p.a.up = true;
      again.reconnected();
      await tester.pump();
      expect(p.them.lines.single.text, 'queued');
      again.dispose();
      p.dispose();
    });
  });

  group('sealed store', () {
    test('round-trips, holds no plain text, and refuses the wrong key', () async {
      final dir = Directory.systemTemp.createTempSync('rw');
      final f = File('${dir.path}/cache/s/t.bin');
      final key = Uint8List.fromList(List.generate(32, (i) => i));
      final s = SealedFileThreadStore(f, key);
      await s.save('{"d":"ZQX-CANARY-7731"}');
      expect(await s.load(), '{"d":"ZQX-CANARY-7731"}');
      expect(String.fromCharCodes(f.readAsBytesSync()).contains('CANARY'), isFalse);
      final wrong = SealedFileThreadStore(f, Uint8List(32));
      await expectLater(wrong.load(), throwsA(anything));
      dir.deleteSync(recursive: true);
    });
  });

  group('unread and search', () {
    testWidgets('unread counts their lines after the last seen one; search finds text', (tester) async {
      final p = Pair();
      for (var i = 0; i < 5; i++) {
        p.them.send('line $i about physics');
        p.now = p.now.add(const Duration(seconds: 1));
      }
      await tester.pump();
      expect(p.me.unread(), hasLength(5));
      p.me.seen(p.me.lines[1].id);
      expect(p.me.unread(), hasLength(3));
      expect(p.me.search('LINE 3'), [p.me.lines[3].id]);
      expect(p.me.search('physics'), hasLength(5));
      await tester.pump(const Duration(seconds: 2));
      p.dispose();
    });
  });

  group('text shape (11.2, 11.3, 11.8)', () {
    Line l(bool mine, int minute) => Line(id: '$mine$minute', mine: mine, at: DateTime(2026, 12, 13, 20, minute), text: 'x');
    test('groups: same author within 3 minutes', () {
      final ls = [l(true, 0), l(true, 2), l(true, 4), l(false, 5), l(true, 6), l(true, 20)];
      expect([for (var i = 0; i < ls.length; i++) groupPos(ls, i)],
          [GroupPos.top, GroupPos.middle, GroupPos.bottom, GroupPos.single, GroupPos.single, GroupPos.single]);
    });

    test('day labels', () {
      final now = DateTime(2026, 12, 13, 21);
      expect(dayLabel(DateTime(2026, 12, 13, 1), now), 'Today');
      expect(dayLabel(DateTime(2026, 12, 12, 23), now), 'Yesterday');
      expect(dayLabel(DateTime(2026, 12, 9), now), 'Wednesday');
      expect(dayLabel(DateTime(2026, 11, 12), now), '12 Nov 2026');
      expect(clockLabel(DateTime(2026, 1, 1, 21, 41)), '9:41 pm');
      expect(clockLabel(DateTime(2026, 1, 1, 0, 5)), '12:05 am');
    });

    test('jumbomoji: 1 to 3 emoji and nothing else', () {
      expect(jumboCount('❤️'), 1);
      expect(jumboCount('😂😂'), 2);
      expect(jumboCount('👍🏽 🥺 👨‍👩‍👧'), 3);
      expect(jumboCount('😂😂😂😂'), 0);
      expect(jumboCount('ok 👍'), 0);
      expect(jumboCount('42'), 0);
    });

    test('formatting: bold, italic, strike, code, block, links; markers inside words are left alone', () {
      const base = TextStyle(fontSize: 14);
      const mono = TextStyle(fontFamily: 'mono');
      List<(String, TextStyle?)> run(String s) => [
            for (final sp in styledSpans(s, base, link: const Color(0xFF0000FF), mono: mono)) ((sp as TextSpan).text!, sp.style)
          ];
      final r = run('so *very* _nice_ ~no~ `x=1` see www.nta.ac.in');
      expect(r.firstWhere((e) => e.$1 == 'very').$2!.fontWeight, FontWeight.w700);
      expect(r.firstWhere((e) => e.$1 == 'nice').$2!.fontStyle, FontStyle.italic);
      expect(r.firstWhere((e) => e.$1 == 'no').$2!.decoration, TextDecoration.lineThrough);
      expect(r.firstWhere((e) => e.$1 == 'x=1').$2, mono);
      expect(r.firstWhere((e) => e.$1 == 'www.nta.ac.in').$2!.decoration, TextDecoration.underline);
      expect(run('snake_case_name').map((e) => e.$1).join(), 'snake_case_name');
      expect(run('snake_case_name').every((e) => e.$2!.fontStyle != FontStyle.italic), isTrue);
      expect(run('```a *b*```').single, ('a *b*', mono));
      expect(preview('*hi*\nthere'), 'hi there');
      expect(emojiSuggestions('hea').map((e) => e.value), containsAll(['❤️', '😍']));
    });
  });
}

class _Capture implements Link {
  bool fail = false;
  int attempts = 0;
  void Function(List<Map<String, Object?>>)? _h;
  @override
  set onOps(void Function(List<Map<String, Object?>> ops) handler) => _h = handler;
  @override
  Future<void> push(List<Map<String, Object?>> ops) async {
    attempts++;
    if (fail) throw StateError('down');
  }

  void deliver(List<Map<String, Object?>> ops) => _h!(ops);
}

// Regression tests for what the multi-device stress run (test/stress_emulator_test.dart) found. Fast: no emulator.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/crypto/session.dart';
import 'package:rankwise/margin/keepsakes.dart';
import 'package:rankwise/margin/thread.dart';
import 'package:rankwise/sync/rtdb.dart';

class NullLink implements Link {
  final pushed = <List<Map<String, Object?>>>[];
  @override
  Future<void> push(List<Map<String, Object?>> ops) async => pushed.add(jsonDecode(jsonEncode(ops)).cast<Map<String, Object?>>().toList());
  @override
  set onOps(void Function(List<Map<String, Object?>> ops) handler) => receive = handler;
  late void Function(List<Map<String, Object?>> ops) receive;
}

Map<String, Object?> t(String id, int at, String x) => {'o': 't', 'id': id, 'at': at, 'x': x, 'u': 'u-$id'};

void main() {
  test('push ids made one after another in the same millisecond sort in the order they were made', () {
    final ids = [for (var i = 0; i < 5000; i++) Rtdb.pushId()];
    expect([...ids]..sort(), ids);
    expect(ids.toSet().length, ids.length);
  });

  test('a receiver tries a chain without spoiling it, so a restarted sender (chain back at 1) is still read', () async {
    final root = Uint8List.fromList(List.generate(32, (i) => i));
    final send1 = await SendChain.start(root), recv = await RecvChain.start(root);
    for (var i = 0; i < 5; i++) {
      final k = await send1.next();
      final p = await recv.peek(k.seq, DateTime(2026));
      expect(p.key, k.key);
      p.commit();
    }
    // A peek that is not committed leaves the chain as it was.
    final probe = await recv.peek(9, DateTime(2026));
    probe.toString();
    expect(recv.nextExpected, 6);
    // The sender's app restarts: seq 1 again. The old chain refuses it; a fresh chain opens it.
    final send2 = await SendChain.start(root);
    final k1 = await send2.next();
    expect(() => recv.peek(k1.seq, DateTime(2026)), throwsA(isA<ChainException>()));
    final fresh = await RecvChain.start(root);
    expect((await fresh.peek(k1.seq, DateTime(2026))).key, k1.key);
  });

  test('a reaction, edit or delete that arrives before its line is applied when the line arrives', () {
    final link = NullLink();
    final th = Thread(link: link, deviceId: 'me');
    link.receive([
      {'o': 'r', 'id': 'x', 'v': '👍', 'at': 5, 'u': 'r1'},
      {'o': 'e', 'id': 'x', 'x': 'edited', 'at': 6, 'u': 'e1'},
    ]);
    expect(th.lines, isEmpty);
    link.receive([t('x', 1, 'first')]);
    expect(th.lines.single.text, 'edited');
    expect(th.lines.single.theirReaction, '👍');
    // The same for my own other device: a star and a delete before the line.
    th.receiveOwn([{'o': 'sr', 'id': 'y', 'v': true, 'u': 's1'}, {'o': 'd', 'id': 'y', 'u': 'd1'}]);
    th.receiveOwn([t('y', 2, 'mine')]);
    expect(th.byId('y'), isNull, reason: 'deleted for everyone before it arrived: it never shows');
    expect(th.wasErased('y'), isTrue);
    th.dispose();
  });

  test('my phone and my Mac react to the same line at once: the later one wins on every device, whatever the order', () {
    final early = {'o': 'r', 'id': 'x', 'v': '❤️', 'at': 100, 'u': 'p-1'}, late = {'o': 'r', 'id': 'x', 'v': '😂', 'at': 200, 'u': 'm-1'};
    for (final order in [
      [early, late],
      [late, early],
    ]) {
      final link = NullLink();
      final th = Thread(link: link, deviceId: 'b1');
      link.receive([t('x', 1, 'hi')]);
      for (final op in order) {
        link.receive([Map.of(op)]);
      }
      expect(th.lines.single.theirReaction, '😂');
      final own = Thread(link: NullLink(), deviceId: 'a3');
      own.receiveOwn([t('x', 1, 'hi')]);
      for (final op in order) {
        own.receiveOwn([Map.of(op)]);
      }
      expect(own.lines.single.myReaction, '😂');
      th.dispose();
      own.dispose();
    }
  });

  test('edits from two of my devices settle on the later one everywhere', () {
    final e1 = {'o': 'e', 'id': 'x', 'x': 'one', 'at': 100, 'u': 'p-1'}, e2 = {'o': 'e', 'id': 'x', 'x': 'two', 'at': 200, 'u': 'm-1'};
    for (final order in [
      [e1, e2],
      [e2, e1],
    ]) {
      final link = NullLink();
      final th = Thread(link: link, deviceId: 'b1');
      link.receive([t('x', 1, 'hi')]);
      for (final op in order) {
        link.receive([Map.of(op)]);
      }
      expect(th.lines.single.text, 'two');
      th.dispose();
    }
  });

  test('one malformed change never blocks the changes after it', () {
    final link = NullLink();
    final th = Thread(link: link, deviceId: 'me');
    link.receive([
      {'o': 't', 'id': 'bad', 'u': 'u0'}, // no time, no text
      {'o': 'k', 's': 99, 'ids': ['x'], 'u': 'u1'},
      t('x', 1, 'still here'),
    ]);
    expect(th.lines.single.text, 'still here');
    th.dispose();
  });

  test('stamps survive a restart, and the saved file keeps a bounded list of seen changes', () async {
    final link = NullLink();
    final store = MemoryThreadStore();
    final th = Thread(link: link, deviceId: 'me', store: store);
    link.receive([for (var i = 0; i < 25000; i++) t('l$i', i, 'n')]);
    link.receive([{'o': 'r', 'id': 'l1', 'v': '😮', 'at': 500, 'u': 'r-late'}]);
    await th.save();
    final again = Thread(link: NullLink(), deviceId: 'me', store: store);
    await again.restore();
    expect(again.byId('l1')!.theirReactionStamp, isNotNull);
    expect((jsonDecode(store.data!)['seen'] as List).length, lessThanOrEqualTo(20000));
    th.dispose();
    again.dispose();
  });

  test('both people change disappearing notes in the same millisecond: every device settles on the same choice', () {
    final x = {'o': 'dm', 'v': 86400, 'at': 1000, 'u': 'b1-z'}, y = {'o': 'dm', 'v': 604800, 'at': 1000, 'u': 'a2-z'};
    final results = <int>{};
    for (final order in [
      [x, y],
      [y, x],
    ]) {
      final link = NullLink();
      final th = Thread(link: link, deviceId: 'a1');
      for (final op in order) {
        link.receive([Map.of(op)]);
      }
      results.add(th.disappearAfter.inSeconds);
      th.dispose();
    }
    expect(results, hasLength(1));
  });

  test('a pin and an unpin from two devices at once settle the same everywhere; a fourth pin unpins the oldest for all', () async {
    final link = NullLink();
    var now = DateTime(2026, 12, 15, 9);
    final th = Thread(link: link, deviceId: 'a1', clock: () => now);
    link.receive([for (var i = 0; i < 5; i++) t('l$i', i, 'n$i')]);
    for (var i = 0; i < 4; i++) {
      now = now.add(const Duration(seconds: 1));
      th.pin('l$i', true);
    }
    expect(th.pins, ['l1', 'l2', 'l3']);
    for (var i = 0; i < 10; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    final sent = [for (final b in link.pushed) ...b];
    expect(sent.where((o) => o['o'] == 'pn' && o['id'] == 'l0' && o['v'] == false), hasLength(1), reason: 'the push-out is sent');
    final on = {'o': 'pn', 'id': 'l4', 'v': true, 'at': 5000, 'u': 'b-1'}, off = {'o': 'pn', 'id': 'l4', 'v': false, 'at': 6000, 'u': 'a-2'};
    final res = <bool>{};
    for (final order in [
      [on, off],
      [off, on],
    ]) {
      final l2 = NullLink();
      final other = Thread(link: l2, deviceId: 'b2');
      l2.receive([t('l4', 4, 'x')]);
      for (final op in order) {
        l2.receive([Map.of(op)]);
      }
      res.add(other.isPinned('l4'));
      other.dispose();
    }
    expect(res, {false});
    th.dispose();
  });

  test('highlights and the countdown end the same on every device, whatever order the changes arrive in', () {
    final ops = [
      {'o': 'hl', 'id': 'x', 'v': true, 'at': 5},
      {'o': 'hl', 'id': 'x', 'v': true, 'at': 7},
      {'o': 'hl', 'id': 'y', 'v': true, 'at': 6},
      {'o': 'hl', 'id': 'y', 'v': false, 'at': 6},
      {'o': 'cd', 'x': 'exam a', 'v': 1800000000000, 'at': 9},
      {'o': 'cd', 'x': 'exam b', 'v': 1800000500000, 'at': 9},
    ];
    final results = <String>{};
    for (final order in [ops, ops.reversed.toList(), [ops[1], ops[3], ops[5], ops[0], ops[2], ops[4]]]) {
      final k = Keepsakes(send: (_) {});
      for (final op in order) {
        k.receive(Map.of(op), own: false);
      }
      results.add('${k.highlights}|${k.countdown?.label}');
      k.dispose();
    }
    expect(results, hasLength(1), reason: results.join(' / '));
    expect(results.single, '[y, x]|exam b');
  });
}

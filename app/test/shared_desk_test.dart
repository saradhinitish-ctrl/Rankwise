import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/margin/shared_desk.dart';
import 'package:rankwise/margin/thread.dart';

/// Two people, each with a thread and a desk, wired back to back.
class DeskPair {
  DeskPair() {
    final (a, b) = LoopLink.pair();
    this.a = a;
    this.b = b;
    me = Thread(link: a, clock: () => now, deviceId: 'me');
    them = Thread(link: b, clock: () => now, deviceId: 'them');
    myDesk = SharedDesk(deviceId: 'me', send: me.queueOp, clock: () => now, store: myStore);
    theirDesk = SharedDesk(deviceId: 'them', send: them.queueOp, clock: () => now);
    me.onExtraOp = (op, {required own}) => myDesk.receive(op, own: own);
    them.onExtraOp = (op, {required own}) => theirDesk.receive(op, own: own);
  }
  DateTime now = DateTime(2026, 12, 15, 21, 0);
  late LoopLink a, b;
  late Thread me, them;
  late SharedDesk myDesk, theirDesk;
  final myStore = MemoryThreadStore();
  void tick() => now = now.add(const Duration(seconds: 1));
  void dispose() {
    me.dispose();
    them.dispose();
    myDesk.dispose();
    theirDesk.dispose();
  }
}

List<Offset> line(double y) => [for (var i = 0; i <= 20; i++) Offset(i / 20, y)];

void main() {
  group('rough work board', () {
    testWidgets('a stroke shows on the other side; undo takes back only mine; clear wipes both', (tester) async {
      final p = DeskPair();
      p.myDesk.addStroke(line(0.2), color: 1, width: 5);
      p.tick();
      p.theirDesk.addStroke(line(0.6));
      await tester.pump();
      expect(p.theirDesk.strokes, hasLength(2));
      expect(p.myDesk.strokes, hasLength(2));
      expect(p.theirDesk.strokes.first.mine, isFalse);
      expect(p.theirDesk.strokes.first.color, 1);
      expect(p.theirDesk.strokes.first.points.first.dy, closeTo(0.2, 0.001));
      expect(p.myDesk.undoStroke(), isTrue);
      await tester.pump();
      expect(p.theirDesk.strokes.single.mine, isTrue, reason: 'their own stroke stays');
      expect(p.myDesk.undoStroke(), isFalse, reason: 'I cannot undo theirs');
      p.tick();
      p.myDesk.clearBoard();
      await tester.pump();
      expect(p.theirDesk.strokes, isEmpty);
      p.dispose();
    });

    testWidgets('a stroke drawn before a clear but arriving after it stays wiped', (tester) async {
      final p = DeskPair();
      p.a.peerUp = false;
      p.myDesk.addStroke(line(0.5));
      await tester.pump();
      p.tick();
      p.theirDesk.clearBoard();
      await tester.pump();
      p.a.peerUp = true;
      p.a.releaseHeld();
      await tester.pump();
      expect(p.theirDesk.strokes, isEmpty);
      expect(p.myDesk.strokes, isEmpty);
      p.dispose();
    });

    test('long strokes are thinned and packed small', () {
      final pts = [for (var i = 0; i < 2000; i++) Offset(i / 2000, (i % 50) / 50)];
      final s = Stroke.simplify(pts);
      expect(s.length, lessThanOrEqualTo(240));
      expect(s.last, pts.last);
      final packed = Stroke.pack(s);
      expect(packed.length, lessThan(240 * 9));
      final back = Stroke.unpack(packed);
      expect(back.length, s.length);
      expect((back[10] - s[10]).distance, lessThan(0.002));
    });
  });

  group('study music and targets', () {
    testWidgets('tracks and targets sync both ways; a tick and a removal reach the other side', (tester) async {
      final p = DeskPair();
      final tr = p.myDesk.addTrack('Lo-fi for physics', link: 'https://example.com/list')!;
      p.tick();
      final tg = p.theirDesk.addTarget('Sunrise at the lake')!;
      await tester.pump();
      expect(p.theirDesk.tracks.single.v['t'], 'Lo-fi for physics');
      expect(p.theirDesk.tracks.single.mine, isFalse);
      expect(p.myDesk.targets.single.v['t'], 'Sunrise at the lake');
      expect(p.myDesk.targets.single.mine, isFalse);
      p.tick();
      p.myDesk.tick(tg.id, true);
      await tester.pump();
      expect(p.theirDesk.targets.single.v['d'], isTrue);
      expect(p.theirDesk.targets.single.mine, isTrue, reason: 'who made it never changes');
      p.tick();
      p.theirDesk.remove(tr.id);
      await tester.pump();
      expect(p.myDesk.tracks, isEmpty);
      expect(p.myDesk.addTrack('   '), isNull);
      expect(p.myDesk.addTarget(''), isNull);
      p.dispose();
    });

    testWidgets('two changes to one target at once end the same on both sides', (tester) async {
      final p = DeskPair();
      final tg = p.myDesk.addTarget('Mock test together')!;
      await tester.pump();
      p.a.peerUp = false;
      p.b.peerUp = false;
      p.tick();
      p.myDesk.tick(tg.id, true);
      p.theirDesk.tick(tg.id, true);
      p.theirDesk.tick(tg.id, false);
      await tester.pump();
      p.a.peerUp = true;
      p.b.peerUp = true;
      p.a.releaseHeld();
      p.b.releaseHeld();
      await tester.pump();
      expect(p.myDesk.targets.single.v['d'], p.theirDesk.targets.single.v['d']);
      p.dispose();
    });

    testWidgets('done targets sink below open ones, most recent first', (tester) async {
      final p = DeskPair();
      final a = p.myDesk.addTarget('a')!;
      p.tick();
      p.myDesk.addTarget('b');
      p.tick();
      final c = p.myDesk.addTarget('c')!;
      p.tick();
      p.myDesk.tick(a.id, true);
      p.tick();
      p.myDesk.tick(c.id, true);
      expect(p.myDesk.targets.map((x) => x.v['t']), ['b', 'c', 'a']);
      p.dispose();
    });
  });

  group('every device', () {
    testWidgets('my other device mirrors as mine; a new device gets the whole desk; a restart keeps it', (tester) async {
      final p = DeskPair();
      p.myDesk.addTarget('Finish organic revision');
      p.myDesk.addStroke(line(0.3));
      p.tick();
      p.theirDesk.addTrack('Rain sounds');
      await tester.pump();
      // An op from one of my own devices is mine.
      final other = SharedDesk(deviceId: 'me2', send: (_) {});
      other.receive({'o': 'tb', 'it': p.myDesk.targets.single.toJson()}, own: true);
      expect(other.targets.single.mine, isTrue);
      // A newly linked device of mine gets everything from a snapshot.
      final fresh = SharedDesk(deviceId: 'me3', send: (_) {});
      fresh.mergeSnapshot(p.myDesk.snapshot());
      expect(fresh.targets.single.mine, isTrue);
      expect(fresh.tracks.single.mine, isFalse);
      expect(fresh.strokes, hasLength(1));
      // The other person's restored device reads it the other way round.
      final theirNew = SharedDesk(deviceId: 'them2', send: (_) {});
      theirNew.mergeSnapshot(p.myDesk.snapshot(), flip: true);
      expect(theirNew.targets.single.mine, isFalse);
      expect(theirNew.tracks.single.mine, isTrue);
      // Restart.
      await tester.runAsync(() => p.myDesk.save());
      final again = SharedDesk(deviceId: 'me', send: (_) {}, store: p.myStore);
      await tester.runAsync(again.restore);
      expect(again.targets, hasLength(1));
      expect(again.tracks, hasLength(1));
      expect(again.strokes, hasLength(1));
      for (final d in [other, fresh, theirNew, again]) {
        d.dispose();
      }
      p.dispose();
    });

    test('a snapshot for a new device stays under its size budget, keeping the newest strokes', () {
      var now = DateTime(2026, 12, 15);
      final d = SharedDesk(deviceId: 'me', send: (_) {}, clock: () => now = now.add(const Duration(seconds: 1)));
      for (var i = 0; i < 300; i++) {
        d.addStroke([for (var k = 0; k < 200; k++) Offset(k / 200, ((k * 7 + i) % 100) / 100)]);
      }
      d.addTarget('keep me');
      final s = d.snapshot(budget: 100000);
      expect(s.length, lessThan(110000));
      final fresh = SharedDesk(deviceId: 'me2', send: (_) {})..mergeSnapshot(s);
      expect(fresh.targets, hasLength(1));
      expect(fresh.strokes.last.id, d.strokes.last.id);
      expect(jsonDecode(s), isA<Map>());
    });

    testWidgets('desk ops never become lines in the notes', (tester) async {
      final p = DeskPair();
      p.myDesk.addTarget('x');
      await tester.pump();
      expect(p.them.lines, isEmpty);
      expect(p.me.lines, isEmpty);
      p.dispose();
    });
  });
}

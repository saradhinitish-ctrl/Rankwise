import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/margin/keepsakes.dart';
import 'package:rankwise/margin/media.dart';

Att _att(String blob, AttKind kind) => Att(kind: kind, blob: blob, key: Uint8List.fromList(List.filled(32, 9)), hash: Uint8List(32), size: 10, ms: kind == AttKind.voice ? 4200 : 0);

void main() {
  testWidgets('time capsule: photos and a voice sealed with the note; the reader fetches the bytes at once but gets the '
      'media keys only on the day; restored and merged copies keep it', (tester) async {
    var now = DateTime(2026, 12, 15, 9);
    final ops = <Map<String, Object?>>[];
    final mine = Keepsakes(send: ops.add, clock: () => now);
    final theirs = Keepsakes(send: (_) {}, clock: () => now);
    final fetched = <String>[];
    theirs.onBlobs = fetched.addAll;

    final att = [_att('blob-p1', AttKind.photo), _att('blob-p2', AttKind.photo), _att('blob-v1', AttKind.voice)];
    final l = (await tester.runAsync(() => mine.write(title: 'Our first year', text: 'Everything from this year.', openAt: DateTime(2027, 2, 14, 7), att: att)))!;
    expect(l.capsule, isTrue);
    expect(l.att, hasLength(3));

    final lt = ops.firstWhere((o) => o['o'] == 'lt');
    // Nothing in the clear but the blob ids: no media key, no text.
    final wire = jsonEncode(lt);
    expect(wire.contains(base64.encode(att.first.key)), isFalse);
    expect(wire.contains('Everything'), isFalse);
    expect(lt['bl'], ['blob-p1', 'blob-p2', 'blob-v1']);

    theirs.receive(lt, own: false);
    expect(fetched, ['blob-p1', 'blob-p2', 'blob-v1'], reason: 'fetched now, before the relay sweeps them');
    final sealed = theirs.letter(l.id)!;
    expect(sealed.text, isNull);
    expect(sealed.att, isEmpty);

    now = DateTime(2027, 2, 14, 7, 1);
    expect(mine.releaseDue(), 1);
    final ltk = ops.lastWhere((o) => o['o'] == 'ltk');
    theirs.receive(ltk, own: false);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    final open = theirs.letter(l.id)!;
    expect(open.text, 'Everything from this year.');
    expect([for (final a in open.att) a.blob], ['blob-p1', 'blob-p2', 'blob-v1']);
    expect(open.att.last.kind, AttKind.voice);
    expect(open.att.last.ms, 4200);

    // After a relaunch the capsule opens again from what was kept.
    final again = Keepsakes(send: (_) {}, clock: () => now);
    await tester.runAsync(() => again.restore(theirs.snapshot()));
    expect(again.letter(l.id)!.att, hasLength(3));

    // A plain letter is unchanged.
    final p = (await tester.runAsync(() => mine.write(title: 'x', text: '{"cap":1}', openAt: now)))!;
    expect(p.capsule, isFalse);
    final plain = Keepsakes(send: (_) {}, clock: () => now);
    for (final o in ops.where((o) => o['id'] == p.id)) {
      plain.receive(o, own: false);
    }
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    expect(plain.letter(p.id)!.text, '{"cap":1}');
    for (final k in [mine, theirs, again, plain]) {
      k.dispose();
    }
  });
}

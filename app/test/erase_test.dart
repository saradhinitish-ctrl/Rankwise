// Phase 9 unit checks: hold to erase (17.3), and a late save after a wipe leaves nothing behind (17.2).
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/margin/desk_session.dart';
import 'package:rankwise/margin/sealed_store.dart';
import 'package:rankwise/ui/margin/desk_host.dart';
import 'package:rankwise/ui/theme.dart';
import 'package:rankwise/vault/local_stores.dart';

Widget host(Widget w) => RwTheme(night: false, child: Directionality(textDirection: TextDirection.ltr, child: Center(child: w)));

void main() {
  testWidgets('hold to erase fires after a 3 s hold and not before', (t) async {
    var n = 0;
    await t.pumpWidget(host(HoldToErase(onErase: () async => n++)));
    final g = await t.startGesture(t.getCenter(find.byKey(const Key('erase-hold')).last));
    await t.pump(); // the ring starts on this frame
    await t.pump(const Duration(milliseconds: 2900));
    expect(n, 0);
    await t.pump(const Duration(milliseconds: 200));
    expect(n, 1);
    await g.up();
    await t.pump(const Duration(seconds: 4));
    expect(n, 1, reason: 'fires once');
  });

  testWidgets('letting go early cancels', (t) async {
    var n = 0;
    await t.pumpWidget(host(HoldToErase(onErase: () async => n++)));
    final g = await t.startGesture(t.getCenter(find.byKey(const Key('erase-hold')).last));
    await t.pump();
    await t.pump(const Duration(milliseconds: 2900));
    await g.up();
    await t.pump(const Duration(seconds: 4));
    expect(n, 0);
  });

  test('a save that lands after the private folder is wiped does not recreate it', () async {
    final tmp = await Directory.systemTemp.createTemp('late');
    final dir = Directory('${tmp.path}/cache/s')..createSync(recursive: true);
    final f = SealedFile(File('${dir.path}/t.bin'), Uint8List(32), 't');
    await f.write('{"x":1}');
    expect(await f.read(), '{"x":1}');
    await FolderAreaData(dir).deleteAll();
    await FolderAreaData(dir).deleteAll(); // twice at once is fine (PIN path and watch)
    await f.write('{"x":2}');
    expect(dir.existsSync(), isFalse);
    await tmp.delete(recursive: true);
  });

  test('the thread store makes its folder once, and never again after a wipe', () async {
    final tmp = await Directory.systemTemp.createTemp('late2');
    final dir = Directory('${tmp.path}/cache/s');
    final s = SealedFileThreadStore(File('${dir.path}/t.bin'), Uint8List(32));
    await s.save('{"x":1}');
    expect(dir.existsSync(), isTrue);
    await FolderAreaData(dir).deleteAll();
    await s.save('{"x":2}');
    expect(dir.existsSync(), isFalse);
    await tmp.delete(recursive: true);
  });
}

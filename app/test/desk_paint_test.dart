// The Android home-screen card is drawn in Dart (same design as the Mac card). Set DESK_PNG_DIR to write the images.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/practice/desk_card.dart';
import 'package:rankwise/practice/desk_paint.dart';
import 'package:rankwise/practice/desk_widget.dart';
import 'package:rankwise/practice/progress.dart';

import 'support/ui_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<ui.Image> decode(List<int> png) async {
    final codec = await ui.instantiateImageCodec(Uint8List.fromList(png));
    return (await codec.getNextFrame()).image;
  }

  test('draws the card at 3x, and the turn changes only the full stop', () async {
    await loadAppFonts();
    const p = ProgressSnapshot(streak: 21, solvedToday: 12, dailyGoal: 20);
    final out = Platform.environment['DESK_PNG_DIR'];
    final pngs = <String, List<int>>{};
    for (final night in [false, true]) {
      for (final turn in [false, true]) {
        final f = DeskFace.build(on: true, exam: DateTime(2028, 1, 20), now: DateTime(2026, 12, 15), p: p, turn: turn);
        final png = await DeskPaint.png(f, night: night);
        pngs['${night ? 'night' : 'day'}-${turn ? 'turn' : 'quiet'}'] = png;
        if (out != null) File('$out/desk-${night ? 'night' : 'day'}-${turn ? 'turn' : 'quiet'}.png').writeAsBytesSync(png);
      }
    }
    final a = await decode(pngs['day-quiet']!), b = await decode(pngs['day-turn']!);
    expect((a.width, a.height), (912, 492));
    final ra = (await a.toByteData())!, rb = (await b.toByteData())!;
    var minX = 1 << 30, maxX = -1, minY = 1 << 30, maxY = -1;
    for (var y = 0; y < a.height; y++) {
      for (var x = 0; x < a.width; x++) {
        final i = (y * a.width + x) * 4;
        if (ra.getUint32(i) != rb.getUint32(i)) {
          if (x < minX) minX = x;
          if (x > maxX) maxX = x;
          if (y < minY) minY = y;
          if (y > maxY) maxY = y;
        }
      }
    }
    expect(maxX, greaterThan(0), reason: 'the turn must change something');
    expect(maxX - minX, lessThan(40), reason: 'only a dot-sized area changes');
    expect(maxY - minY, lessThan(40));
  });

  test('the Android card comes in slices that answer taps: one per unit above, one per bottom line below', () async {
    await loadAppFonts();
    const p = ProgressSnapshot(streak: 21, solvedToday: 12, dailyGoal: 20);
    final f = DeskFace.build(on: true, exam: DateTime(2028, 1, 20), now: DateTime(2026, 12, 16), p: p, turn: true);
    expect(f.counts.map((c) => c.$2), [' months to go', ' weeks to go', ' days to go']);
    final pay = await deskWidgetPayload(f);
    expect(pay['line'], 'JEE Main 2028 · Session 1 · 13 months to go');
    final out = Platform.environment['DESK_PNG_DIR'];
    for (final t in ['day', 'night']) {
      final ups = (pay['up_$t'] as List).cast<Uint8List>(), lows = (pay['low_$t'] as List).cast<Uint8List>();
      expect(ups, hasLength(3));
      expect(lows, hasLength(DeskPaint.infos));
      for (final (i, png) in ups.indexed) {
        final img = await decode(png);
        expect((img.width, img.height), (912, (DeskPaint.split * 3).round()));
        if (out != null) File('$out/up$i-$t.png').writeAsBytesSync(png);
      }
      for (final (i, png) in lows.indexed) {
        final img = await decode(png);
        expect((img.width, img.height), (912, ((DeskPaint.height - DeskPaint.split) * 3).round()));
        if (out != null) File('$out/low$i-$t.png').writeAsBytesSync(png);
      }
      // Each tap shows something different.
      expect(ups.toSet().length, 3);
      expect(lows.toSet().length, 3);
    }
    // The slices are the card: above + below, stacked, is the whole card pixel for pixel.
    final whole = await decode(await DeskPaint.png(f, night: false));
    final a = await decode((pay['up_day'] as List).first as List<int>), b = await decode((pay['low_day'] as List).first as List<int>);
    final rw = (await whole.toByteData())!, ra = (await a.toByteData())!, rb = (await b.toByteData())!;
    var off = 0;
    for (var y = 0; y < whole.height; y++) {
      for (var x = 0; x < whole.width; x += 7) {
        final w = rw.getUint32((y * whole.width + x) * 4);
        final s = y < a.height ? ra.getUint32((y * a.width + x) * 4) : rb.getUint32(((y - a.height) * b.width + x) * 4);
        if ((w - s).abs() > 0x01010101) off++;
      }
    }
    expect(off, lessThan(whole.width * 2 ~/ 7), reason: 'at most a seam row differs');
  });

}

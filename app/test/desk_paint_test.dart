// The Android home-screen card is drawn in Dart (same design as the Mac card). Set DESK_PNG_DIR to write the images.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/practice/desk_card.dart';
import 'package:rankwise/practice/desk_paint.dart';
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
}

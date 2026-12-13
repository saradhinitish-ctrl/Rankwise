import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../theme.dart';
import 'book.dart';

/// The 256×256 grain tile (5.3), decoded once and shared. Call [load] before the first frame.
class Grain {
  static ui.Image? image;
  static Future<void> load([AssetBundle? bundle]) async {
    if (image != null) return;
    final data = await (bundle ?? rootBundle).load('assets/grain.png');
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    image = (await codec.getNextFrame()).image;
  }
}

/// Paper surface: fill colour, grain (Day multiply 3.5%, Night screen 4%; off with Increase Contrast),
/// and optional ruled lines every 28 pt at 60% plus the 1.5 pt margin line 44 pt from the left (5.3).
class Paper extends StatelessWidget {
  const Paper({super.key, this.color, this.ruled = false, this.marginLine = false, this.laid = false, this.gutter = false, this.ruleOffset = 0, this.radius, this.child});
  final Color? color;
  final bool ruled, marginLine;

  /// Laid paper: faint chain lines every 38 pt. [gutter]: the shadow where the page meets the cover on its left.
  final bool laid, gutter;
  final double ruleOffset;
  final double? radius;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    final painter = _PaperPainter(
      color: color ?? rw.p.paper,
      night: rw.night,
      grain: rw.access.increaseContrast ? null : Grain.image,
      rule: ruled ? rw.p.rule.withValues(alpha: 0.6) : null,
      margin: marginLine ? rw.p.margin.withValues(alpha: 0.35) : null,
      ruleOffset: ruleOffset,
      radius: radius,
      tooth: rw.access.increaseContrast ? null : BookTextures.tooth,
      mottle: rw.access.increaseContrast ? null : BookTextures.mottle,
      laid: laid ? rw.p.inkSoft.withValues(alpha: rw.night ? 0.05 : 0.06) : null,
      gutter: gutter,
    );
    // RepaintBoundary caches the pattern layer so grain is never redrawn per frame (5.3).
    return RepaintBoundary(child: CustomPaint(painter: painter, child: child));
  }
}

class _PaperPainter extends CustomPainter {
  _PaperPainter({required this.color, required this.night, this.grain, this.rule, this.margin, this.ruleOffset = 0, this.radius,
      this.tooth, this.mottle, this.laid, this.gutter = false});
  final ui.Image? tooth, mottle;
  final Color? laid;
  final bool gutter;
  final Color color;
  final bool night;
  final ui.Image? grain;
  final Color? rule, margin;
  final double ruleOffset;
  final double? radius;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    if (radius != null) {
      canvas.save();
      canvas.clipRSuperellipse(RSuperellipse.fromRectAndRadius(rect, Radius.circular(radius!)));
    }
    canvas.drawRect(rect, Paint()..color = color);
    if (rule != null) {
      final paint = Paint()..color = rule!..strokeWidth = 1;
      for (double y = 28 + ruleOffset; y < size.height; y += 28) {
        canvas.drawLine(Offset(0, y + 0.5), Offset(size.width, y + 0.5), paint);
      }
    }
    if (margin != null) {
      canvas.drawLine(const Offset(44, 0), Offset(44, size.height), Paint()..color = margin!..strokeWidth = 1.5);
    }
    if (laid != null) {
      final paint = Paint()..color = laid!..strokeWidth = 1;
      for (double x = 37.5; x < size.width; x += 38) {
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
      }
    }
    if (mottle != null && tooth != null) {
      // Book stock: slow mottle and fine tooth, multiplied in by day and lifted faintly at night.
      canvas.drawRect(rect, BookTextures.tile(mottle!, blend: night ? BlendMode.screen : BlendMode.multiply, opacity: night ? 0.05 : 0.32));
      canvas.drawRect(rect, BookTextures.tile(tooth!, blend: night ? BlendMode.screen : BlendMode.multiply, opacity: night ? 0.10 : 0.5));
    } else if (grain != null) {
      final paint = Paint()
        ..shader = ImageShader(grain!, TileMode.repeated, TileMode.repeated, Matrix4.identity().storage)
        ..blendMode = night ? BlendMode.screen : BlendMode.multiply
        ..color = Color.fromRGBO(0, 0, 0, night ? 0.04 : 0.035);
      canvas.drawRect(rect, paint);
    }
    if (gutter) {
      final g = Rect.fromLTWH(0, 0, math.min(70, size.width), size.height);
      canvas.drawRect(g, Paint()
        ..shader = LinearGradient(colors: [
          Color.fromRGBO(60, 40, 15, night ? 0.5 : 0.26),
          Color.fromRGBO(60, 40, 15, night ? 0.15 : 0.07),
          const Color(0x00000000),
        ], stops: const [0, 0.37, 1]).createShader(g));
    }
    if (radius != null) canvas.restore();
  }

  @override
  bool shouldRepaint(_PaperPainter old) => old.color != color || old.night != night || old.grain != grain ||
      old.rule != rule || old.margin != margin || old.tooth != tooth || old.laid != laid || old.gutter != gutter || old.ruleOffset != ruleOffset || old.radius != radius;
}

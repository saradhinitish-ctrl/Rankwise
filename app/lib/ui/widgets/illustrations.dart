import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../design/tokens.g.dart';
import '../theme.dart';

/// Risograph-style illustrations (5.5): 2 pt ink outline with round caps, fills from the highlighter 100 and 500 steps,
/// fill offset 2 pt down-right from the outline.
abstract class _Riso extends CustomPainter {
  _Riso(this.p);
  final PaletteTokens p;

  Paint fill(Color c) => Paint()..color = c;
  Paint get ink => Paint()
    ..color = p.ink
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  /// Draws [path] filled (offset 2 pt down-right) then outlined.
  void riso(Canvas c, Path path, Color color) {
    c.drawPath(path.shift(const Offset(2, 2)), fill(color));
    c.drawPath(path, ink);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Comet: the "no attempts yet" illustration for the diagnostic invitation (5.9).
class CometArt extends StatelessWidget {
  const CometArt({super.key, this.size = 96});
  final double size;
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _CometPainter(context.pal));
}

class _CometPainter extends _Riso {
  _CometPainter(super.p);
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 96);
    final tail = Path()
      ..moveTo(14, 20)
      ..quadraticBezierTo(46, 34, 60, 50)
      ..quadraticBezierTo(50, 62, 38, 70)
      ..quadraticBezierTo(30, 44, 14, 20)
      ..close();
    riso(canvas, tail, p.marigold100);
    for (final (a, b) in [(const Offset(26, 46), const Offset(36, 58)), (const Offset(34, 30), const Offset(46, 42))]) {
      canvas.drawLine(a, b, ink);
    }
    final head = Path()..addOval(Rect.fromCircle(center: const Offset(62, 58), radius: 16));
    riso(canvas, head, p.sky500);
    canvas.drawCircle(const Offset(57, 53), 3.5, fill(p.card));
    // Two sparkles.
    for (final c in [const Offset(80, 22), const Offset(20, 80)]) {
      canvas.drawLine(c - const Offset(0, 5), c + const Offset(0, 5), ink);
      canvas.drawLine(c - const Offset(5, 0), c + const Offset(5, 0), ink);
    }
  }
}

/// Flame for the streak sticker.
class FlameArt extends StatelessWidget {
  const FlameArt({super.key, this.size = 28, this.lit = true});
  final double size;
  final bool lit;
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size(size * 0.8, size), painter: _FlamePainter(context.pal, lit));
}

class _FlamePainter extends _Riso {
  _FlamePainter(super.p, this.lit);
  final bool lit;

  /// The flame always sits on a light sticker, so it keeps Day ink in Night too.
  @override
  Paint get ink => super.ink..color = paletteLight.ink;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.height / 32);
    final outer = Path()
      ..moveTo(12, 2)
      ..cubicTo(14, 10, 22, 12, 22, 21)
      ..cubicTo(22, 27, 17.5, 30, 12, 30)
      ..cubicTo(6.5, 30, 2, 27, 2, 21)
      ..cubicTo(2, 15, 7, 13, 8, 8)
      ..cubicTo(10, 11, 10, 13, 10, 14)
      ..cubicTo(12, 10, 12, 6, 12, 2)
      ..close();
    riso(canvas, outer, lit ? p.marigold500 : p.paperSunken);
    final inner = Path()
      ..moveTo(12, 17)
      ..cubicTo(14, 20, 16, 21.5, 16, 24.5)
      ..cubicTo(16, 27, 14, 28, 12, 28)
      ..cubicTo(10, 28, 8, 27, 8, 24.5)
      ..cubicTo(8, 21.5, 11, 20, 12, 17)
      ..close();
    canvas.drawPath(inner.shift(const Offset(1, 1)), fill(lit ? p.coral500 : p.rule));
  }
}

/// Two paper planes looping around each other (5.9); static frame here, the Room animates it.
class PaperPlanesArt extends StatelessWidget {
  const PaperPlanesArt({super.key, this.size = 120, this.t = 0});
  final double size, t;
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _PlanesPainter(context.pal, t));
}

class _PlanesPainter extends _Riso {
  _PlanesPainter(super.p, this.t);
  final double t;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 120);
    final loop = Paint()
      ..color = (p.inkSoft)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    final path = Path();
    for (var i = 0; i <= 60; i++) {
      final a = i / 60 * 2 * math.pi;
      final pt = Offset(60 + 40 * math.sin(a), 60 + 22 * math.sin(2 * a));
      i == 0 ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
    }
    for (final m in path.computeMetrics()) {
      for (double d = 0; d < m.length; d += 8) {
        canvas.drawPath(m.extractPath(d, d + 3), loop);
      }
    }
    void plane(Offset at, double angle, Color color) {
      canvas.save();
      canvas.translate(at.dx, at.dy);
      canvas.rotate(angle);
      final body = Path()
        ..moveTo(14, 0)
        ..lineTo(-12, -9)
        ..lineTo(-6, 0)
        ..lineTo(-12, 9)
        ..close();
      riso(canvas, body, color);
      canvas.drawLine(const Offset(-6, 0), const Offset(14, 0), ink);
      canvas.restore();
    }

    final a1 = t * 2 * math.pi, a2 = a1 + math.pi;
    plane(Offset(60 + 40 * math.sin(a1), 60 + 22 * math.sin(2 * a1)), math.atan2(44 * math.cos(2 * a1), 40 * math.cos(a1)), p.sky500);
    plane(Offset(60 + 40 * math.sin(a2), 60 + 22 * math.sin(2 * a2)), math.atan2(44 * math.cos(2 * a2), 40 * math.cos(a2)), p.grape500);
  }
}

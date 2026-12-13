import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../theme.dart';

/// Highlighter swipe (5.3): a 500-colour stroke at 35%, skewed −2°, 70% of the text height, offset 2 pt down,
/// drawn in from left to right in 0.28 s when it becomes active.
class Highlight extends StatelessWidget {
  const Highlight({super.key, required this.child, required this.active, this.hue = Hue.sky, this.instant = false});
  final Widget child;
  final bool active, instant;
  final Hue hue;

  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    final color = rw.p.hue(hue).c500.withValues(alpha: 0.35);
    final duration = instant || rw.access.reduceMotion ? Duration.zero : const Duration(milliseconds: 280);
    return TweenAnimationBuilder<double>(
      tween: Tween(end: active ? 1 : 0),
      duration: duration,
      curve: Curves.easeOutCubic,
      builder: (context, t, child) => CustomPaint(painter: _SwipePainter(color, t), child: child),
      child: child,
    );
  }
}

class _SwipePainter extends CustomPainter {
  _SwipePainter(this.color, this.t);
  final Color color;
  final double t;
  @override
  void paint(Canvas canvas, Size size) {
    if (t <= 0) return;
    final h = size.height * 0.7;
    final top = (size.height - h) / 2 + 2;
    canvas.save();
    canvas.translate(0, top + h / 2);
    canvas.transform((Matrix4.identity()..setEntry(0, 1, math.tan(-2 * math.pi / 180))).storage);
    final rect = Rect.fromLTWH(-3, -h / 2, (size.width + 6) * t, h);
    canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(3)), Paint()..color = color);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SwipePainter o) => o.t != t || o.color != color;
}

/// Washi tape strip (5.3): marigold 100 at 70% with torn ends. One per screen at most.
class Tape extends StatelessWidget {
  const Tape({super.key, this.width = 96, this.angle = -0.06});
  final double width, angle;
  @override
  Widget build(BuildContext context) => Transform.rotate(
        angle: angle,
        child: CustomPaint(size: Size(width, 26), painter: _TapePainter(context.pal.marigold100.withValues(alpha: 0.7))),
      );
}

class _TapePainter extends CustomPainter {
  _TapePainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..moveTo(0, 0);
    // Torn ends: a fixed zig-zag so the tape looks the same every launch.
    const teeth = [0.0, 3.0, 1.0, 4.0, 0.5, 3.5, 1.5, 2.5];
    for (var i = 0; i <= 7; i++) {
      path.lineTo(teeth[i], size.height * i / 7);
    }
    path.lineTo(size.width - teeth[3], size.height);
    for (var i = 7; i >= 0; i--) {
      path.lineTo(size.width - teeth[(i + 3) % 8], size.height * i / 7);
    }
    path.close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_TapePainter o) => o.color != color;
}

/// Numbers on a monospaced-digit grid that roll digit by digit when they change (5.4, 5.12 item 3).
class RollingNumber extends StatelessWidget {
  const RollingNumber(this.value, {super.key, required this.style});
  final String value;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final reduce = context.rw.access.reduceMotion;
    final chars = value.split('');
    return Row(mainAxisSize: MainAxisSize.min, children: [
      for (var i = 0; i < chars.length; i++)
        AnimatedSwitcher(
          key: ValueKey('slot${chars.length - i}'),
          duration: Duration(milliseconds: reduce ? 150 : 300),
          transitionBuilder: (child, anim) {
            if (reduce) return FadeTransition(opacity: anim, child: child);
            return ClipRect(
              child: SlideTransition(
                position: Tween(begin: const Offset(0, 0.6), end: Offset.zero).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutBack)),
                child: FadeTransition(opacity: anim, child: child),
              ),
            );
          },
          child: Text(chars[i], key: ValueKey('${chars.length - i}:${chars[i]}'), style: style),
        ),
    ]);
  }
}

/// Daily goal ring: track in rule, progress in the given hue, round caps.
class GoalRing extends StatelessWidget {
  const GoalRing({super.key, required this.done, required this.goal, this.size = 96, this.hue = Hue.sky, this.child});
  final int done, goal;
  final double size;
  final Hue hue;
  final Widget? child;
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final frac = goal == 0 ? 0.0 : (done / goal).clamp(0.0, 1.0);
    return TweenAnimationBuilder<double>(
      tween: Tween(end: frac),
      duration: Duration(milliseconds: context.rw.access.reduceMotion ? 0 : 500),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) => CustomPaint(
        size: Size.square(size),
        painter: _RingPainter(p.rule, p.hue(hue).c500, t),
        child: SizedBox.square(dimension: size, child: Center(child: child)),
      ),
      child: child,
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.track, this.fill, this.t);
  final Color track, fill;
  final double t;
  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 10.0;
    final rect = (Offset.zero & size).deflate(stroke / 2);
    canvas.drawArc(rect, 0, math.pi * 2, false, Paint()..color = track..style = PaintingStyle.stroke..strokeWidth = stroke);
    if (t > 0) {
      canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * t, false,
          Paint()..color = fill..style = PaintingStyle.stroke..strokeWidth = stroke..strokeCap = StrokeCap.round);
    }
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.t != t || o.fill != fill || o.track != track;
}

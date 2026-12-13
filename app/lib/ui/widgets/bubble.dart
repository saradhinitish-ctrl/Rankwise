import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../theme.dart';
import 'paper.dart';

enum TickState { pending, sent, delivered, read }

/// A chat bubble. Outgoing bubbles are masks over one gradient drawn in window coordinates (5.2.1), so a bubble near the
/// top of the window is blue and one near the bottom violet. Incoming: card face, 1 pt rule border, 0/1/0 rule shadow.
class Bubble extends StatelessWidget {
  const Bubble({super.key, required this.text, required this.outgoing, this.time, this.ticks, this.edited = false});
  final String text;
  final bool outgoing, edited;
  final String? time;
  final TickState? ticks;

  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    final p = rw.p;
    final fg = outgoing ? const Color(0xFFFFFFFF) : p.ink;
    final meta = outgoing ? const Color(0xB8FFFFFF) : p.inkSoft; // tickGrey: white 72% on outgoing, inkSoft on incoming
    final body = Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 12, 6),
      child: Wrap(alignment: WrapAlignment.end, crossAxisAlignment: WrapCrossAlignment.end, spacing: 8, children: [
        Text(text, style: rw.type.body.copyWith(color: fg)),
        if (time != null)
          Row(mainAxisSize: MainAxisSize.min, children: [
            if (edited) Text('edited ', style: rw.type.caption.copyWith(color: meta)),
            Text(time!, style: rw.type.caption.copyWith(color: meta)),
            if (ticks != null) ...[const SizedBox(width: 4), Ticks(state: ticks!, color: meta, readColor: p.tickRead)],
          ]),
      ]),
    );
    final shape = RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(20));
    if (!outgoing) {
      return DecoratedBox(
        decoration: ShapeDecoration(
          color: p.bubbleIn,
          shape: shape.copyWith(side: BorderSide(color: p.rule)),
          shadows: [BoxShadow(color: p.rule, offset: const Offset(0, 1))],
        ),
        child: body,
      );
    }
    return CustomPaint(painter: _WindowGradientPainter(p.bubbleOutFrom, p.bubbleOutTo, Grain.image), child: body);
  }
}

class _WindowGradientPainter extends CustomPainter {
  _WindowGradientPainter(this.from, this.to, this.grain);
  final Color from, to;
  final ui.Image? grain;

  @override
  void paint(Canvas canvas, Size size) {
    // Work out where the window is, in this bubble's local coordinates, from the current transform.
    final m = Matrix4.fromFloat64List(canvas.getTransform());
    final inv = Matrix4.tryInvert(m) ?? Matrix4.identity();
    final view = WidgetsBinding.instance.platformDispatcher.views.first;
    final winH = view.physicalSize.height; // canvas transform is in physical pixels
    final top = MatrixUtils.transformPoint(inv, Offset.zero);
    final bottom = MatrixUtils.transformPoint(inv, Offset(0, winH));
    final rect = Offset.zero & size;
    final shape = RSuperellipse.fromRectAndRadius(rect, const Radius.circular(20));
    canvas.drawRSuperellipse(shape, Paint()
      ..shader = LinearGradient(colors: [from, to], begin: Alignment.topCenter, end: Alignment.bottomCenter)
          .createShader(Rect.fromPoints(Offset(0, top.dy), Offset(size.width, math.max(bottom.dy, top.dy + 1)))));
    if (grain != null) {
      canvas.save();
      canvas.clipRSuperellipse(shape);
      canvas.drawRect(rect, Paint()
        ..shader = ImageShader(grain!, TileMode.repeated, TileMode.repeated, Matrix4.identity().storage)
        ..blendMode = BlendMode.overlay
        ..color = const Color.fromRGBO(0, 0, 0, 0.02));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_WindowGradientPainter o) => true; // position-dependent: repaint every frame it moves
}

/// Tick glyphs (5.8): clock while pending, one tick when sent, two when delivered, two in tickRead when read.
class Ticks extends StatelessWidget {
  const Ticks({super.key, required this.state, required this.color, required this.readColor});
  final TickState state;
  final Color color, readColor;
  @override
  Widget build(BuildContext context) => Semantics(
        label: switch (state) { TickState.pending => 'Sending', TickState.sent => 'Sent', TickState.delivered => 'Delivered', TickState.read => 'Read' },
        child: CustomPaint(size: const Size(18, 12), painter: _TickPainter(state, state == TickState.read ? readColor : color)),
      );
}

class _TickPainter extends CustomPainter {
  _TickPainter(this.state, this.color);
  final TickState state;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    if (state == TickState.pending) {
      final c = const Offset(9, 6);
      canvas.drawCircle(c, 4.75, paint);
      canvas.drawLine(c, c + const Offset(0, -2.75), paint);
      canvas.drawLine(c, c + const Offset(2, 0), paint);
      return;
    }
    Path tick(double dx) => Path()
      ..moveTo(1 + dx, 6.5)
      ..lineTo(4 + dx, 9.5)
      ..lineTo(10.5 + dx, 2.5);
    canvas.drawPath(tick(state == TickState.sent ? 3 : 0), paint);
    if (state == TickState.delivered || state == TickState.read) canvas.drawPath(tick(5), paint);
  }

  @override
  bool shouldRepaint(_TickPainter o) => o.state != state || o.color != color;
}

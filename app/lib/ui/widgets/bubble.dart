import 'dart:async';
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
/// A change of state animates: the clock's hand turns while sending, the first tick draws on when sent, the second
/// slides in and draws on when delivered, and the colour eases to tickRead when read. A glyph that was already in
/// its state when it appeared just shows, so nothing moves while scrolling.
class Ticks extends StatefulWidget {
  const Ticks({super.key, required this.state, required this.color, required this.readColor, this.shimmer = false});
  final TickState state;
  final Color color, readColor;

  /// One shimmer sweep when this turns read (5.8): only the newest read line asks for it.
  final bool shimmer;
  @override
  State<Ticks> createState() => _TicksState();
}

class _TicksState extends State<Ticks> with TickerProviderStateMixin {
  // Progress of the change into the current state: 1 when settled.
  late final AnimationController _change = AnimationController(vsync: this, duration: const Duration(milliseconds: 320), value: 1);
  // The clock's hand: three turns while the line waits to go out, then it rests (a line stuck offline shows a still clock,
  // and nothing animates forever).
  late final AnimationController _spin = AnimationController(vsync: this, duration: const Duration(milliseconds: 4200));
  TickState? _from;
  Timer? _spinWait;

  bool get _still => context.rw.access.reduceMotion;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncSpin();
  }

  void _syncSpin() {
    if (widget.state == TickState.pending && !_still) {
      // A quick send never shows the hand move; it starts turning only once the wait is noticeable.
      _spinWait ??= Timer(const Duration(milliseconds: 900), () {
        if (mounted && widget.state == TickState.pending && _spin.value == 0) _spin.forward();
      });
    } else {
      _spinWait?.cancel();
      _spinWait = null;
      _spin.stop();
      _spin.value = 0;
    }
  }

  @override
  void didUpdateWidget(Ticks old) {
    super.didUpdateWidget(old);
    if (old.state != widget.state) {
      _from = old.state;
      if (_still) {
        _change.value = 1;
      } else {
        _change.forward(from: 0);
      }
    }
    _syncSpin();
  }

  @override
  void dispose() {
    _spinWait?.cancel();
    _change.dispose();
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    return Semantics(
      label: switch (state) { TickState.pending => 'Sending', TickState.sent => 'Sent', TickState.delivered => 'Delivered', TickState.read => 'Read' },
      child: AnimatedBuilder(
        animation: Listenable.merge([_change, _spin]),
        builder: (context, _) {
          final t = Curves.easeOutCubic.transform(_change.value);
          final from = _from;
          var color = state == TickState.read ? widget.readColor : widget.color;
          if (state == TickState.read && from != null && from != TickState.read) color = Color.lerp(widget.color, widget.readColor, t)!;
          final ticks = CustomPaint(
            size: const Size(18, 12),
            painter: _TickPainter(state, color, from: from, t: _change.isAnimating ? t : 1, spin: _spin.value),
          );
          if (!widget.shimmer || state != TickState.read || from == TickState.read || !_change.isAnimating) return ticks;
          // A 40% white band crosses the ticks once, over the first 0.35 s of the colour change.
          final band = (_change.value / (350 / 320)).clamp(0.0, 1.0) * 1.6 - 0.3;
          return ShaderMask(
            blendMode: BlendMode.srcATop,
            shaderCallback: (r) => LinearGradient(
              colors: const [Color(0x00FFFFFF), Color(0x66FFFFFF), Color(0x00FFFFFF)],
              stops: [(band - 0.2).clamp(0.0, 1.0), band.clamp(0.0, 1.0), (band + 0.2).clamp(0.0, 1.0)],
            ).createShader(r),
            child: ticks,
          );
        },
      ),
    );
  }
}

class _TickPainter extends CustomPainter {
  _TickPainter(this.state, this.color, {this.from, this.t = 1, this.spin = 0});
  final TickState state;
  final TickState? from;
  final Color color;
  final double t, spin;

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
      final a = spin * 3 * 2 * math.pi;
      canvas.drawLine(c, c + Offset(2.75 * math.sin(a), -2.75 * math.cos(a)), paint);
      canvas.drawLine(c, c + const Offset(2, 0), paint);
      return;
    }
    Path tick(double dx) => Path()
      ..moveTo(1 + dx, 6.5)
      ..lineTo(4 + dx, 9.5)
      ..lineTo(10.5 + dx, 2.5);
    // Draws the first [f] of a path, so a tick is written on rather than switched on.
    void draw(Path path, double f) {
      if (f >= 1) {
        canvas.drawPath(path, paint);
        return;
      }
      if (f <= 0) return;
      for (final m in path.computeMetrics()) {
        canvas.drawPath(m.extractPath(0, m.length * f), paint);
      }
    }

    final two = state == TickState.delivered || state == TickState.read;
    final wasDouble = from == TickState.delivered || from == TickState.read;
    if (!two) {
      // Sent: the single tick writes itself on.
      draw(tick(3), from == TickState.pending ? t : 1);
      return;
    }
    if (wasDouble || from == null) {
      draw(tick(0), 1);
      draw(tick(5), 1);
      return;
    }
    // Into delivered: the first tick slides left into place while the second writes itself on beside it.
    final dx = from == TickState.sent ? 3 * (1 - t) : 0.0;
    draw(tick(dx), from == TickState.pending ? (t * 2).clamp(0.0, 1.0) : 1);
    draw(tick(5), ((t - 0.25) / 0.75).clamp(0.0, 1.0));
  }

  @override
  bool shouldRepaint(_TickPainter o) => o.state != state || o.color != color || o.t != t || o.spin != spin || o.from != from;
}

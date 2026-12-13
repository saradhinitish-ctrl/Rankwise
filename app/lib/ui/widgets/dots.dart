import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Three dots that each scale 0.6 → 1.0 → 0.6, fade 0.4 → 1 → 0.4 and rise 2 pt, sine ease, 1.2 s loop, 0.2 s stagger (5.8).
class TypingDots extends StatefulWidget {
  const TypingDots({super.key, required this.color, this.dot = 6, this.gap = 4, this.animate = true});
  final Color color;
  final double dot, gap;
  final bool animate;
  @override
  State<TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<TypingDots> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200));

  @override
  void initState() {
    super.initState();
    if (widget.animate) _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) => Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < 3; i++) ...[
          if (i > 0) SizedBox(width: widget.gap),
          _dot(((_c.value - i * 0.2 / 1.2) % 1.0 + 1.0) % 1.0),
        ],
      ]),
    );
  }

  Widget _dot(double t) {
    final k = (math.sin(t * 2 * math.pi - math.pi / 2) + 1) / 2; // 0 → 1 → 0, sine ease
    return Transform.translate(
      offset: Offset(0, -2 * k),
      child: Transform.scale(
        scale: 0.6 + 0.4 * k,
        child: Container(
          width: widget.dot,
          height: widget.dot,
          decoration: BoxDecoration(color: widget.color.withValues(alpha: 0.4 + 0.6 * k), shape: BoxShape.circle),
        ),
      ),
    );
  }
}

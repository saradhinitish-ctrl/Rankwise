import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../theme.dart';

/// Sticker (5.3): 2.5 pt white die-cut border, 1.5 pt graphite outline outside it, shadow 0/2/0 ink at 12%,
/// rotated by a fixed −3° to +3° seeded by its id so it never jitters between launches.
class Sticker extends StatelessWidget {
  const Sticker({super.key, required this.id, required this.child, this.fill, this.circle = false, this.padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 4)});
  final String id;
  final Widget child;
  final Color? fill;
  final bool circle;
  final EdgeInsetsGeometry padding;

  /// Stable rotation in radians from the id (FNV-1a hash, not String.hashCode, which may change between runs).
  static double rotationFor(String id) {
    var h = 0x811C9DC5;
    for (final c in id.codeUnits) {
      h = ((h ^ c) * 0x01000193) & 0xFFFFFFFF;
    }
    final deg = (h % 601) / 100.0 - 3.0; // −3.00 … +3.00
    return deg * math.pi / 180;
  }

  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    final p = rw.p;
    final ShapeBorder inner = circle ? const CircleBorder() : RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(10));
    final ShapeBorder outer = circle ? const CircleBorder() : RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(12.5));
    return Transform.rotate(
      angle: rotationFor(id),
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: const Color(0xFFFFFFFF),
          shape: outer is CircleBorder
              ? CircleBorder(side: BorderSide(color: p.graphite, width: rw.outline))
              : RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(12.5), side: BorderSide(color: p.graphite, width: rw.outline)),
          shadows: [BoxShadow(color: const Color(0xFF1B2240).withValues(alpha: 0.12), offset: const Offset(0, 2))],
        ),
        child: Padding(
          padding: const EdgeInsets.all(2.5),
          child: DecoratedBox(
            decoration: ShapeDecoration(color: fill ?? p.marigold100, shape: inner),
            child: Padding(padding: padding, child: child),
          ),
        ),
      ),
    );
  }
}

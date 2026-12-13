import 'package:flutter/widgets.dart';

import '../theme.dart';
import 'paper.dart';

/// Card: a box ruled onto the page, as in a printed workbook. A slightly lighter stock, a hairline frame with a
/// second hairline 3 pt inside it, square corners (radius 2), and a faint lift (Night: frame only).
class RwCard extends StatelessWidget {
  const RwCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.radius = 2, this.color, this.ruled = false});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? color;
  final bool ruled;

  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    final p = rw.p;
    final shape = RoundedSuperellipseBorder(
      borderRadius: BorderRadius.circular(radius),
      side: BorderSide(color: rw.access.increaseContrast ? p.graphite : p.inkFaint.withValues(alpha: 0.55), width: rw.access.increaseContrast ? 2 : 1),
    );
    final inner = Border.all(color: p.inkFaint.withValues(alpha: 0.3), width: 0.6);
    // Shadows go on a rounded rect: blur hides the tiny difference from the continuous corner, and BoxDecoration
    // blurs reliably where ShapeDecoration with a superellipse did not.
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: rw.night
            ? const []
            : [
                BoxShadow(color: p.ink.withValues(alpha: 0.05), offset: const Offset(0, 6), blurRadius: 16, spreadRadius: -6),
              ],
      ),
      child: Paper(
        color: color ?? p.card.withValues(alpha: rw.night ? 1 : 0.55),
        radius: radius,
        ruled: ruled,
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: ShapeDecoration(shape: shape),
          child: Stack(children: [
            Padding(padding: padding, child: child),
            Positioned.fill(
              left: 3, top: 3, right: 3, bottom: 3,
              child: IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(border: inner))),
            ),
          ]),
        ),
      ),
    );
  }
}

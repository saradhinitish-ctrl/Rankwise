import 'package:flutter/widgets.dart';

import '../theme.dart';
import 'paper.dart';

/// Card (5.3): radius 16 continuous corners, 1 pt rule border, paper-edge shadow 0/1/0 rule and lift 0/8/24 ink at 6%
/// (Night: border only). Grain sits on the card face.
class RwCard extends StatelessWidget {
  const RwCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.radius = 16, this.color, this.ruled = false});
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
      side: BorderSide(color: rw.access.increaseContrast ? p.graphite : p.rule, width: rw.access.increaseContrast ? 2 : 1),
    );
    // Shadows go on a rounded rect: blur hides the tiny difference from the continuous corner, and BoxDecoration
    // blurs reliably where ShapeDecoration with a superellipse did not.
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: rw.night
            ? const []
            : [
                BoxShadow(color: p.rule, offset: const Offset(0, 1)),
                BoxShadow(color: p.ink.withValues(alpha: 0.06), offset: const Offset(0, 8), blurRadius: 24),
              ],
      ),
      child: Paper(
        color: color ?? p.card,
        radius: radius,
        ruled: ruled,
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: ShapeDecoration(shape: shape),
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

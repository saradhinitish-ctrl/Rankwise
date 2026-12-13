import 'package:flutter/widgets.dart';

import '../../design/tokens.g.dart';
import '../theme.dart';

/// A selectable filter pill (6.2 Practice filters).
class FilterPill extends StatelessWidget {
  const FilterPill({super.key, required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    final p = rw.p;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: ShapeDecoration(
            color: selected ? p.sky100 : p.card,
            shape: RoundedSuperellipseBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: selected ? p.sky500 : p.rule, width: selected ? 1.5 : 1),
            ),
          ),
          // The 100 step stays light in Night, so selected labels keep Day ink.
          child: Text(label, style: rw.type.callout.copyWith(color: selected ? paletteLight.ink : p.ink, fontWeight: selected ? FontWeight.w600 : null)),
        ),
      ),
    );
  }
}

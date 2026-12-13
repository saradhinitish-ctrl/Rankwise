import 'package:flutter/widgets.dart';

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
            // Chosen pills are inked in solid; the rest are a pencilled outline on the page.
            color: selected ? rw.pencil : null,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(2),
              side: BorderSide(color: selected ? rw.pencil : p.inkFaint.withValues(alpha: 0.7), width: 1),
            ),
          ),
          child: Text(label, style: rw.type.callout.copyWith(color: selected ? p.paper : p.ink, fontStyle: selected ? null : FontStyle.italic)),
        ),
      ),
    );
  }
}

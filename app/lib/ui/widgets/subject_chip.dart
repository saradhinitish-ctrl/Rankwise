import 'package:flutter/widgets.dart';

import '../theme.dart';

/// A small subject tag: 100-step fill with the family's text colour, radius xs.
class SubjectChip extends StatelessWidget {
  const SubjectChip({super.key, required this.subjectId, required this.label});
  final String subjectId, label;
  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    final h = rw.p.hue(subjectHue(subjectId));
    // On Night paper the 100 step is still light, so the label uses Day ink to keep 4.5:1.
    return DecoratedBox(
      decoration: ShapeDecoration(color: h.c100, shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(6))),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: Text(label, style: rw.type.caption.copyWith(color: const Color(0xFF1B2240))),
      ),
    );
  }
}

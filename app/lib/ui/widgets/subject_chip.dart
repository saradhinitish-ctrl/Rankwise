import 'package:flutter/widgets.dart';

import '../theme.dart';

/// A subject tag as a printed paper sets it: small caps in the subject's ink, no fill.
class SubjectChip extends StatelessWidget {
  const SubjectChip({super.key, required this.subjectId, required this.label});
  final String subjectId, label;
  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    final h = rw.p.hue(subjectHue(subjectId));
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: Text(label.toLowerCase(), style: rw.type.label.copyWith(color: h.text, fontSize: 13)),
    );
  }
}

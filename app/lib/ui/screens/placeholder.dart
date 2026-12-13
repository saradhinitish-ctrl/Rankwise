import 'package:flutter/widgets.dart';

import '../theme.dart';
import '../widgets/empty_state.dart';
import '../widgets/illustrations.dart';

/// A section whose content is built from real use: shows its honest empty state.
class SectionEmpty extends StatelessWidget {
  const SectionEmpty({super.key, required this.title, required this.emptyTitle, required this.line, this.action});
  final String title, emptyTitle, line;
  final Widget? action;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(40, 32, 40, 40),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: context.type.title1),
        Expanded(child: EmptyState(art: const CometArt(size: 112), title: emptyTitle, line: line, action: action)),
      ]),
    );
  }
}

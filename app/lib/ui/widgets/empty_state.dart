import 'package:flutter/widgets.dart';

import '../theme.dart';

/// Illustrated empty state with one helpful line (5.9, 5.12 item 4).
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.art, required this.title, required this.line, this.action});
  final Widget art;
  final String title, line;
  final Widget? action;
  @override
  Widget build(BuildContext context) {
    final t = context.type;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          art,
          const SizedBox(height: 16),
          Text(title, style: t.title2, textAlign: TextAlign.center),
          const SizedBox(height: 8),
          Text(line, style: t.body.copyWith(color: context.pal.inkSoft), textAlign: TextAlign.center),
          if (action != null) ...[const SizedBox(height: 20), action!],
        ]),
      ),
    );
  }
}

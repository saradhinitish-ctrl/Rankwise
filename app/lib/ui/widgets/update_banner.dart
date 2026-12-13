import 'package:material_ui/material_ui.dart';

import '../../practice/updates.dart';
import '../theme.dart';
import 'card.dart';
import 'keycap.dart';

/// A verified update waiting for its one tap (19.4). Practice-only words; it sits in a corner and never blocks.
class UpdateBanner extends StatelessWidget {
  const UpdateBanner({super.key, required this.updater});
  final Updater updater;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: updater,
      builder: (context, _) {
        final r = updater.ready;
        if (r == null) return const SizedBox.shrink();
        final t = context.type;
        return Align(
          alignment: Alignment.bottomRight,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 340),
              child: RwCard(
                key: const ValueKey('update-banner'),
                padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Text('Rankwise ${r.version} is ready', style: t.bodyEmph),
                      const SizedBox(height: 2),
                      Text('New questions and fixes. Takes a few seconds.', style: t.caption),
                    ]),
                  ),
                  const SizedBox(width: 12),
                  Keycap(
                    key: const ValueKey('update-go'),
                    label: 'Update',
                    tone: KeycapTone.mint,
                    loading: updater.installing,
                    onPressed: updater.installing ? null : () => updater.install(),
                  ),
                ]),
              ),
            ),
          ),
        );
      },
    );
  }
}

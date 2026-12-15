import 'package:material_ui/material_ui.dart';

import '../../practice/updates.dart';
import '../theme.dart';
import 'card.dart';
import 'keycap.dart';

/// A verified update waiting for its one tap (19.4).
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
          alignment: Alignment.topCenter,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 340),
                child: RwCard(
                  key: const ValueKey('update-banner'),
                  padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Rankwise ${r.version} is ready',
                              style: t.bodyEmph,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'New questions and fixes. Takes a few seconds.',
                              style: t.caption,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Keycap(
                        key: const ValueKey('update-go'),
                        label: 'Update',
                        tone: KeycapTone.mint,
                        loading: updater.installing,
                        onPressed: updater.installing
                            ? null
                            : () => updater.install(),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Kira (15 Dec): when an update is ready, opening the app says so at once, without a trip to Settings. A card in the
/// middle of the screen: Install (the same one tap as the banner) or Later (until the app is next opened; the banner
/// stays meanwhile). It only shows over Practice, never over the private area.
class UpdatePrompt extends StatefulWidget {
  const UpdatePrompt({super.key, required this.updater});
  final Updater updater;

  @override
  State<UpdatePrompt> createState() => _UpdatePromptState();
}

class _UpdatePromptState extends State<UpdatePrompt> with WidgetsBindingObserver {
  bool later = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    // Opened again: ask the feed now (a new build shows within moments), and show the card again if one is waiting.
    if (later) setState(() => later = false);
    widget.updater.poll();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.updater,
      builder: (context, _) {
        final u = widget.updater;
        if (u.ready == null || later) return const SizedBox.shrink();
        final rw = context.rw;
        return Positioned.fill(
          child: ColoredBox(
            color: const Color(0x66000000),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 360),
                  child: RwCard(
                    key: const ValueKey('update-prompt'),
                    color: rw.p.card,
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('The update is ready for you to install', style: rw.type.title2),
                        const SizedBox(height: 8),
                        Text('Rankwise ${u.ready!.version}: new questions and fixes. Takes a few seconds.', style: rw.type.caption),
                        const SizedBox(height: 18),
                        Row(
                          children: [
                            Expanded(
                              child: Keycap(
                                key: const ValueKey('update-later'),
                                label: 'Later',
                                tone: KeycapTone.ghost,
                                expand: true,
                                onPressed: u.installing ? null : () => setState(() => later = true),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Keycap(
                                key: const ValueKey('update-install'),
                                label: 'Install',
                                tone: KeycapTone.mint,
                                expand: true,
                                loading: u.installing,
                                onPressed: u.installing ? null : () => u.install(),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

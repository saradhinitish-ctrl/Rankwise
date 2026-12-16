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

/// Kira (15 Dec, 16 Dec): when a newer build is out, opening the app says so at once, without a trip to Settings,
/// and Settings > Check for updates opens this same card. Minimal: one line, the version, Later and "Okay, update".
/// It shows as soon as the feed names the build; the file is fetched meanwhile, and a tap before it arrives installs
/// it the moment it checks out. Later hides it until the app is next opened. Only over Practice, never the private area.
class UpdatePrompt extends StatefulWidget {
  const UpdatePrompt({super.key, required this.updater});
  final Updater updater;

  @override
  State<UpdatePrompt> createState() => _UpdatePromptState();
}

class _UpdatePromptState extends State<UpdatePrompt> with WidgetsBindingObserver {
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
    widget.updater.show();
    widget.updater.poll();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.updater,
      builder: (context, _) {
        final u = widget.updater;
        final f = u.offered;
        final show = f != null && !u.hidden;
        final rw = context.rw;
        final busy = u.installing || u.fetching;
        return Positioned.fill(
          child: IgnorePointer(
            ignoring: !show,
            child: AnimatedOpacity(
              opacity: show ? 1 : 0,
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
              child: !show
                  ? const SizedBox.shrink()
                  : ColoredBox(
                      color: const Color(0x59000000),
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(28),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 320),
                            child: RwCard(
                              key: const ValueKey('update-prompt'),
                              color: rw.p.card,
                              padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text('Update ready', style: rw.type.title2),
                                  const SizedBox(height: 6),
                                  Text(
                                    u.fetching ? 'Getting Rankwise ${f.version}…' : 'Rankwise ${f.version}',
                                    style: rw.type.caption,
                                  ),
                                  const SizedBox(height: 20),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Keycap(
                                          key: const ValueKey('update-later'),
                                          label: 'Later',
                                          tone: KeycapTone.ghost,
                                          expand: true,
                                          onPressed: busy ? null : u.later,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Keycap(
                                          key: const ValueKey('update-install'),
                                          label: 'Okay, update',
                                          tone: KeycapTone.mint,
                                          expand: true,
                                          loading: busy,
                                          onPressed: busy ? null : () => u.take(),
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
            ),
          ),
        );
      },
    );
  }
}

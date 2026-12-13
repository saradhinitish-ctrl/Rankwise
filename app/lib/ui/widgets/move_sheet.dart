import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import 'card.dart';
import 'keycap.dart';

/// 19.2: the Mac copy is running from the disk image or Downloads (translocated), where updates can't install.
class MoveToApplications {
  static const _ch = MethodChannel('in.rankwise/install');
  static Future<bool> needed() async {
    try {
      return await _ch.invokeMethod<bool>('needsMove') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> move() async => await _ch.invokeMethod<bool>('moveToApplications') ?? false;
}

class MoveSheet extends StatefulWidget {
  const MoveSheet({super.key, required this.move, required this.dismiss});
  final Future<bool> Function() move;
  final VoidCallback dismiss;
  @override
  State<MoveSheet> createState() => _MoveSheetState();
}

class _MoveSheetState extends State<MoveSheet> {
  bool busy = false, failed = false;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final p = context.rw.p;
    return ColoredBox(
      color: p.ink.withValues(alpha: 0.28),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: RwCard(
            key: const ValueKey('move-sheet'),
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Move Rankwise to Applications to finish installing', style: t.title2),
              const SizedBox(height: 8),
              Text(
                  failed
                      ? "That didn't work. Drag Rankwise from the disk image onto Applications, then open it from there."
                      : 'Rankwise is running from the download, so updates can’t install. This moves it and opens it again.',
                  style: t.callout),
              const SizedBox(height: 20),
              Wrap(spacing: 12, runSpacing: 10, children: [
                Keycap(
                  key: const ValueKey('move-go'),
                  label: 'Move to Applications',
                  loading: busy,
                  onPressed: busy
                      ? null
                      : () async {
                          setState(() => busy = true);
                          final ok = await widget.move();
                          if (mounted) {
                            setState(() {
                              busy = false;
                              failed = !ok;
                            });
                          }
                        },
                ),
                Keycap(key: const ValueKey('move-later'), label: 'Not now', tone: KeycapTone.ghost, onPressed: widget.dismiss),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

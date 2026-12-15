import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../sync/beacon.dart';
import 'desk_art.dart';

/// Silent SOS, receiving: a rust strip over the notes while the other person's signal is on. Shows only inside the
/// private area. Updates as their place comes in every 30 s; "Seen" puts it away until a newer signal arrives.
class BeaconStrip extends StatefulWidget {
  const BeaconStrip({super.key, required this.inbox, this.now});
  final BeaconInbox inbox;
  final DateTime Function()? now;

  @override
  State<BeaconStrip> createState() => _BeaconStripState();
}

class _BeaconStripState extends State<BeaconStrip> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    widget.inbox.addListener(_changed);
    _tick = Timer.periodic(const Duration(seconds: 20), (_) => setState(() {}));
    _sync();
  }

  void _changed() {
    if (!mounted) return;
    setState(_sync);
    if (widget.inbox.showing != null) unawaited(HapticFeedback.mediumImpact());
  }

  void _sync() {
    final on = widget.inbox.showing != null && !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    if (on && !_pulse.isAnimating) _pulse.repeat(reverse: true);
    if (!on) _pulse.stop();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void dispose() {
    widget.inbox.removeListener(_changed);
    _tick?.cancel();
    _pulse.dispose();
    super.dispose();
  }

  String _ago(DateTime at) {
    final d = (widget.now ?? DateTime.now)().difference(at);
    if (d.inMinutes < 1) return 'just now';
    if (d.inMinutes < 60) return '${d.inMinutes} min ago';
    return '${d.inHours} h ago';
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.inbox.showing;
    final p = context.desk;
    final t = context.deskType;
    // Readable on the accent in every look.
    final fg = p.rust.computeLuminance() > 0.45 ? const Color(0xFF1B1410) : const Color(0xFFFBF3EA);
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 260),
      switchInCurve: Curves.easeOutCubic,
      layoutBuilder: (current, previous) => Stack(alignment: Alignment.topCenter, children: [...previous, ?current]),
      transitionBuilder: (child, a) => SizeTransition(sizeFactor: a, alignment: Alignment.topCenter, child: FadeTransition(opacity: a, child: child)),
      child: b == null
          ? const SizedBox(key: ValueKey('beacon-none'), width: double.infinity)
          : Padding(
              key: const ValueKey('beacon-strip'),
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: AnimatedBuilder(
                animation: _pulse,
                builder: (context, child) => DecoratedBox(
                  decoration: BoxDecoration(
                    color: p.rust,
                    borderRadius: BorderRadius.circular(6),
                    boxShadow: [BoxShadow(color: p.rust.withValues(alpha: 0.25 + 0.35 * _pulse.value), blurRadius: 6 + 10 * _pulse.value)],
                  ),
                  child: child,
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Row(children: [
                      AnimatedBuilder(
                        animation: _pulse,
                        builder: (context, child) => Transform.scale(scale: 1 + 0.18 * Curves.easeOut.transform(_pulse.value), child: child),
                        child: Icon(Icons.favorite_rounded, color: fg, size: 20),
                      ),
                      const SizedBox(width: 10),
                      Expanded(child: Text('I need you', style: t.small.copyWith(color: fg, fontWeight: FontWeight.w700, fontSize: 16))),
                      Text(_ago(b.at), style: t.small.copyWith(color: fg.withValues(alpha: 0.8), fontSize: 13)),
                    ]),
                    const SizedBox(height: 2),
                    Padding(
                      padding: const EdgeInsets.only(left: 30),
                      child: Text(b.hasPlace ? 'Live place, within ${b.accuracy?.round() ?? '?'} m. Updates every 30 s.' : 'No place shared yet.',
                          style: t.small.copyWith(color: fg.withValues(alpha: 0.9), fontSize: 13)),
                    ),
                    const SizedBox(height: 8),
                    Padding(
                      padding: const EdgeInsets.only(left: 30),
                      child: Wrap(spacing: 8, runSpacing: 6, children: [
                        if (b.hasPlace)
                          _StripPill(key: const ValueKey('beacon-map'), label: 'Open map', fg: fg, filled: true,
                              onTap: () => unawaited(launchUrl(b.mapLink, mode: LaunchMode.externalApplication).catchError((_) => false))),
                        _StripPill(key: const ValueKey('beacon-seen'), label: 'Seen', fg: fg, onTap: widget.inbox.dismiss),
                      ]),
                    ),
                  ]),
                ),
              ),
            ),
    );
  }
}

class _StripPill extends StatelessWidget {
  const _StripPill({super.key, required this.label, required this.fg, required this.onTap, this.filled = false});
  final String label;
  final Color fg;
  final VoidCallback onTap;
  final bool filled;
  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(color: filled ? fg : null, borderRadius: BorderRadius.circular(16), border: Border.all(color: fg.withValues(alpha: 0.85))),
        child: Text(label, style: context.deskType.small.copyWith(color: filled ? p.rust : fg, fontWeight: FontWeight.w600, fontSize: 13.5)),
      ),
    );
  }
}

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons, TextButton;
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
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 260),
      switchInCurve: Curves.easeOutBack,
      transitionBuilder: (child, a) => SizeTransition(sizeFactor: a, child: FadeTransition(opacity: a, child: child)),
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
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(children: [
                    const Icon(Icons.favorite_rounded, color: Color(0xFFF6ECDC), size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                        Text('I need you · ${_ago(b.at)}', style: t.small.copyWith(color: const Color(0xFFF6ECDC), fontWeight: FontWeight.w700)),
                        Text(
                            b.hasPlace
                                ? 'Live place, within ${b.accuracy?.round() ?? '?'} m · updates every 30 s'
                                : 'No place shared yet',
                            style: t.small.copyWith(color: const Color(0xFFF6ECDC), fontSize: 13)),
                      ]),
                    ),
                    if (b.hasPlace)
                      TextButton(
                        key: const ValueKey('beacon-map'),
                        onPressed: () => unawaited(launchUrl(b.mapLink, mode: LaunchMode.externalApplication).catchError((_) => false)),
                        child: const Text('Open map', style: TextStyle(color: Color(0xFFF6ECDC), fontWeight: FontWeight.w700)),
                      ),
                    TextButton(
                      key: const ValueKey('beacon-seen'),
                      onPressed: widget.inbox.dismiss,
                      child: const Text('Seen', style: TextStyle(color: Color(0xFFF6ECDC))),
                    ),
                  ]),
                ),
              ),
            ),
    );
  }
}

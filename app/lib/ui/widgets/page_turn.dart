import 'package:flutter/widgets.dart';

import '../theme.dart';

/// How Rankwise moves between pages: quietly, like a leaf of the practice book settling. The old page goes and the
/// new one settles in with a short drift and a fade, never a hard cut and never a show.
///
/// - Changing section drifts 14 pt from the side it lies on in the contents (Chapters → Practice comes from the right,
///   back to Today from the left).
/// - Opening a set, a sheet or a result ([depth] going up) lays the leaf down from 18 pt below; closing it lifts it.
/// - Reduce Motion: a plain 120 ms crossfade.
class PageTurn extends StatefulWidget {
  const PageTurn({super.key, required this.pageKey, required this.child, this.order = 0, this.depth = 0});
  final String pageKey;
  final Widget child;
  final int order, depth;

  static const duration = Duration(milliseconds: 280);

  @override
  State<PageTurn> createState() => _PageTurnState();
}

class _PageTurnState extends State<PageTurn> {
  // Where the incoming page comes from, worked out when the key changes.
  Offset _from = Offset.zero;
  bool _first = true;

  @override
  void didUpdateWidget(PageTurn old) {
    super.didUpdateWidget(old);
    if (old.pageKey == widget.pageKey) return;
    _first = false;
    if (widget.depth != old.depth) {
      _from = Offset(0, widget.depth > old.depth ? 18 : -10);
    } else if (widget.order != old.order) {
      _from = Offset(widget.order > old.order ? 14 : -14, 0);
    } else {
      _from = const Offset(0, 8);
    }
  }

  // The old page goes at once (so nothing is ever on screen twice); the new one settles in on the paper.
  @override
  Widget build(BuildContext context) => SettleIn(key: ValueKey(widget.pageKey), from: _from, play: !_first, child: widget.child);
}

/// Plays once when it appears: a fade from a faint print and a short drift from [from]. Give it a new key to play
/// again. With [play] false it just shows. Reduce Motion keeps only a short fade.
class SettleIn extends StatefulWidget {
  const SettleIn({super.key, required this.child, this.from = const Offset(0, 8), this.play = true, this.duration = PageTurn.duration});
  final Offset from;
  final bool play;
  final Duration duration;
  final Widget child;
  @override
  State<SettleIn> createState() => _SettleState();
}

class _SettleState extends State<SettleIn> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: widget.duration, value: widget.play ? 0 : 1);
  bool still = false, _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    still = context.rw.access.reduceMotion;
    if (!_started) {
      _started = true;
      if (still) c.duration = const Duration(milliseconds: 120);
      if (widget.play) c.forward();
    }
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: c,
      child: widget.child,
      builder: (context, child) {
        final v = c.value;
        if (v >= 1) return child!;
        final e = Curves.easeOutCubic.transform(v);
        // Fade starts from a faint print, not from nothing, so the page never flashes empty.
        final fade = 0.25 + 0.75 * Curves.easeOut.transform(v);
        if (still) return Opacity(opacity: fade, child: child);
        return Opacity(opacity: fade, child: Transform.translate(offset: widget.from * (1 - e), child: child));
      },
    );
  }
}

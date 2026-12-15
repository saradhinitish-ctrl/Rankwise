import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Silent SOS: set by the app at start. Returns true when the signal went on, false when it went off, null when this
/// device can't send one (not paired yet).
class TodaySignal {
  static Future<bool?> Function()? fire;
}

/// The gesture on Today's date (Kira's silent SOS): press and hold the date for a second and a half, then tap it
/// three times within three seconds. Nothing on screen changes; a short buzz confirms on the phone. The same gesture
/// again stops it. A plain tap or hold does nothing, so the page behaves like any study page.
class DateKnock extends StatefulWidget {
  const DateKnock({super.key, required this.child, this.onKnock});
  final Widget child;
  final Future<bool?> Function()? onKnock;
  static const hold = Duration(milliseconds: 1500), window = Duration(seconds: 3);
  static const taps = 3;

  @override
  State<DateKnock> createState() => _DateKnockState();
}

class _DateKnockState extends State<DateKnock> {
  bool _armed = false;
  int _taps = 0;
  Timer? _window;

  void _arm() {
    _armed = true;
    _taps = 0;
    _window?.cancel();
    _window = Timer(DateKnock.window, () => _armed = false);
  }

  @override
  void dispose() {
    _window?.cancel();
    super.dispose();
  }

  Future<void> _tap() async {
    if (!_armed) return;
    if (++_taps < DateKnock.taps) return;
    _armed = false;
    _window?.cancel();
    final f = widget.onKnock ?? TodaySignal.fire;
    if (f == null) return;
    final on = await f().catchError((_) => null);
    if (on == null) return;
    await HapticFeedback.heavyImpact();
    if (on) {
      await Future<void>.delayed(const Duration(milliseconds: 180));
      await HapticFeedback.heavyImpact();
    }
  }

  @override
  Widget build(BuildContext context) => RawGestureDetector(
        behavior: HitTestBehavior.opaque,
        gestures: {
          LongPressGestureRecognizer: GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
            () => LongPressGestureRecognizer(duration: DateKnock.hold),
            (r) => r.onLongPress = _arm,
          ),
          TapGestureRecognizer: GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
            TapGestureRecognizer.new,
            (r) => r.onTap = () => unawaited(_tap()),
          ),
        },
        child: widget.child,
      );
}

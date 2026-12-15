import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:sensors_plus/sensors_plus.dart';

/// A shake of the phone (Kira, 15 Dec: panic switch). [needed] hard jolts within [window] count; a walk, a bus or a
/// phone put down on a desk does not. Pure, so the thresholds are tested.
class ShakeDetector {
  ShakeDetector({this.threshold = 2.6, this.window = const Duration(milliseconds: 700), this.needed = 3, this.gap = const Duration(milliseconds: 90)});

  /// In g, on the raw accelerometer (gravity included): a phone lying still reads 1.
  final double threshold;
  final Duration window, gap;
  final int needed;
  final List<DateTime> _hits = [];

  /// Feeds one reading in m/s²; true once a shake is complete (then it starts counting afresh).
  bool add(double x, double y, double z, DateTime at) {
    final g = math.sqrt(x * x + y * y + z * z) / 9.80665;
    if (g < threshold) return false;
    if (_hits.isNotEmpty && at.difference(_hits.last) < gap) return false; // one jolt spans several readings
    _hits.add(at);
    _hits.removeWhere((t) => at.difference(t) > window);
    if (_hits.length >= needed) {
      _hits.clear();
      return true;
    }
    return false;
  }
}

/// Volume-down twice within [window] (7.4, Android).
class DoublePress {
  DoublePress({this.window = const Duration(milliseconds: 500)});
  final Duration window;
  DateTime? _last;
  bool press(DateTime at) {
    final l = _last;
    if (l != null && at.difference(l) <= window) {
      _last = null;
      return true;
    }
    _last = at;
    return false;
  }
}

/// Everything that drops the notes to Practice at once, besides Esc Esc and ⌘. (which the area handles itself):
/// volume-down twice and a shake on Android, and on the Mac the moment the screen is shared, mirrored or recorded
/// by something we can see. Runs only while the area is open; [stop] ends every listener.
class DropWatch {
  DropWatch({required this.onDrop, Stream<AccelerometerEvent>? accel, this.shareCheck, this.shareEvery = const Duration(milliseconds: 800), bool? android, bool? mac})
      : _android = android ?? (!kIsWeb && Platform.isAndroid),
        _mac = mac ?? (!kIsWeb && Platform.isMacOS),
        _accel = accel; // ignore: prefer_initializing_formals

  final VoidCallback onDrop;
  final bool _android, _mac;
  final Stream<AccelerometerEvent>? _accel;

  /// Asks the Mac whether the screen is being shared; replaceable in tests.
  final Future<bool> Function()? shareCheck;
  final Duration shareEvery;

  final shake = ShakeDetector();
  final volume = DoublePress();
  StreamSubscription<AccelerometerEvent>? _sub;
  Timer? _share;
  bool _fired = false, _checking = false;

  static const _channel = MethodChannel('in.rankwise/share');

  static Future<bool> macShared() async {
    try {
      return await _channel.invokeMethod<bool>('shared') ?? false;
    } catch (_) {
      return false; // an older build without the check: never drop on a guess
    }
  }

  void start() {
    if (_android) {
      try {
        _sub = (_accel ?? accelerometerEventStream(samplingPeriod: SensorInterval.gameInterval)).listen((e) {
          if (shake.add(e.x, e.y, e.z, DateTime.now())) _fire();
        }, onError: (_) {}, cancelOnError: false);
      } catch (_) {}
      HardwareKeyboard.instance.addHandler(_onKey);
    }
    if (_mac) {
      final check = shareCheck ?? macShared;
      Future<void> tick() async {
        if (_checking || _fired) return;
        _checking = true;
        try {
          if (await check()) _fire();
        } finally {
          _checking = false;
        }
      }

      unawaited(tick()); // already sharing when the notes open: they close straight away
      _share = Timer.periodic(shareEvery, (_) => unawaited(tick()));
    }
  }

  bool _onKey(KeyEvent e) {
    if (e is! KeyDownEvent || e.logicalKey != LogicalKeyboardKey.audioVolumeDown) return false;
    if (volume.press(DateTime.now())) {
      _fire();
      return true;
    }
    return false; // the first press still turns the volume down, as it would anywhere
  }

  void _fire() {
    if (_fired) return;
    _fired = true;
    onDrop();
  }

  void stop() {
    _sub?.cancel();
    _sub = null;
    _share?.cancel();
    _share = null;
    if (_android) HardwareKeyboard.instance.removeHandler(_onKey);
  }
}

import 'dart:async';

import 'package:flutter/services.dart';

/// Screenshot shield (round 2): while the private area is on screen, Android sets FLAG_SECURE (screenshots and
/// recordings come out black, and the app switcher shows a blank card) and the Mac window is excluded from screen
/// capture. Android 14 and later also report a screenshot attempt, and Android 15 a recording that started;
/// [attempts] carries 'shot' or 'rec'. Practice itself is never shielded.
class Shield {
  static const _ch = MethodChannel('in.rankwise/shield');
  static const _ev = EventChannel('in.rankwise/shield/events');
  static Stream<String>? _attempts;

  static Future<void> set(bool on) async {
    try {
      await _ch.invokeMethod('set', {'on': on});
    } catch (_) {
      // Not available (tests, older builds): nothing to shield with.
    }
  }

  static Stream<String> get attempts => _attempts ??= _ev.receiveBroadcastStream().map((e) => '$e').handleError((_) {});
}

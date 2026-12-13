import 'package:flutter/services.dart';

/// 17.3: the app removes itself where the OS allows. Mac: support files, preferences and the bundle, then quit.
/// Android: the system uninstall dialog. Returns true only when the app is really gone (then it is quitting).
class AppRemoval {
  static const _ch = MethodChannel('in.rankwise/system');
  static Future<bool> request() async {
    try {
      return await _ch.invokeMethod<bool>('remove') ?? false;
    } catch (_) {
      return false; // tests and unsupported platforms: the install simply stays a study app (17.4)
    }
  }
}

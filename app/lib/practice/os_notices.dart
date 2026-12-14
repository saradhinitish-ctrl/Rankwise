import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'study_notices.dart';

/// Shows notifications through the OS (14.1, 14.3). Every notification looks the same: app name and icon only,
/// the study text as the body, thread "Study", channel "Study reminders", the bundled soft chime, no badge.
class OsNoticeSink implements NoticeSink {
  OsNoticeSink._(this._p);
  final FlutterLocalNotificationsPlugin _p;

  static const channelId = 'study';
  static const channelName = 'Study reminders';
  static const serviceId = 7;

  static const _android = AndroidNotificationDetails(
    channelId,
    channelName,
    channelDescription: 'Daily practice, revision and test reminders',
    importance: Importance.defaultImportance,
    priority: Priority.defaultPriority,
    sound: RawResourceAndroidNotificationSound('ding'),
    groupKey: 'Study',
    channelShowBadge: false,
    category: AndroidNotificationCategory.reminder,
  );
  static const _darwin = DarwinNotificationDetails(
    presentAlert: true,
    presentBanner: true,
    presentList: true,
    presentSound: true,
    presentBadge: false,
    sound: 'ding.caf',
    threadIdentifier: 'Study',
  );

  /// [onTap] receives the route of a tapped notification, including the one that launched the app.
  static Future<OsNoticeSink> start(void Function(String? route) onTap) async {
    final p = FlutterLocalNotificationsPlugin();
    await p.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        macOS: DarwinInitializationSettings(requestBadgePermission: false),
      ),
      onDidReceiveNotificationResponse: (r) => onTap(r.payload),
    );
    final launch = await p.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) onTap(launch!.notificationResponse?.payload);
    if (Platform.isAndroid) {
      await p.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.requestNotificationsPermission();
    }
    return OsNoticeSink._(p);
  }

  @override
  Future<void> show(int id, String text, String route) =>
      _p.show(id: id, body: text, notificationDetails: const NotificationDetails(android: _android, macOS: _darwin), payload: route);

  @override
  Future<void> cancel(int id) => _p.cancel(id: id);

  /// Whether this device lets Rankwise show notifications (NTF-007). Null when the platform can't say.
  Future<bool?> permitted() async {
    if (Platform.isAndroid) return _p.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.areNotificationsEnabled();
    if (Platform.isMacOS) return (await _p.resolvePlatformSpecificImplementation<MacOSFlutterLocalNotificationsPlugin>()?.checkPermissions())?.isEnabled;
    return null;
  }

  /// Android only: the notification Android requires for the service that keeps the connection alive (14.4). It is
  /// posted to a channel created blocked (importance none), so nothing shows in the shade or on the lock screen and
  /// only the pings from the other person appear (Kira's request; it used to read "Today: 0 of 20 questions").
  /// The old "Daily goal" channel is removed.
  Future<void> keepAlive(String goalText) async {
    if (!Platform.isAndroid) return;
    final a = _p.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await a?.deleteNotificationChannel(channelId: 'goal');
    await a?.startForegroundService(
          id: serviceId,
          body: goalText,
          notificationDetails: const AndroidNotificationDetails('link', 'Background',
              importance: Importance.none, priority: Priority.min, ongoing: true, showWhen: false, channelShowBadge: false,
              silent: true, playSound: false, enableVibration: false, visibility: NotificationVisibility.secret),
          payload: 'today',
          foregroundServiceTypes: {AndroidServiceForegroundType.foregroundServiceTypeRemoteMessaging},
        );
  }
}

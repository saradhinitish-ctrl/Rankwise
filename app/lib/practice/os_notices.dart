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

  /// Android only, and only when the person turns on "Stay connected" (default off): Android insists on showing a
  /// small notice for any service that keeps running in the background, and it can't be hidden. That notice is
  /// the only cost; without it nothing but pings from the other person is ever shown.
  Future<void> keepAlive(String text) async {
    if (!Platform.isAndroid) return;
    final a = _p.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await a?.deleteNotificationChannel(channelId: 'goal');
    await a?.startForegroundService(
          id: serviceId,
          body: text,
          notificationDetails: const AndroidNotificationDetails('stay', 'Staying connected',
              importance: Importance.min, priority: Priority.min, ongoing: true, showWhen: false, channelShowBadge: false, silent: true),
          payload: 'today',
          foregroundServiceTypes: {AndroidServiceForegroundType.foregroundServiceTypeRemoteMessaging},
        );
  }

  /// Stops that service and removes its notice (the default).
  Future<void> stopKeepAlive() async {
    if (!Platform.isAndroid) return;
    final a = _p.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await a?.stopForegroundService();
    await a?.deleteNotificationChannel(channelId: 'goal');
    await a?.deleteNotificationChannel(channelId: 'link');
  }
}

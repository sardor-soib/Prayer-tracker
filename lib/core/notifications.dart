import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:geolocator/geolocator.dart' show Geolocator;
import 'package:timezone/timezone.dart' as tz;

/// Platform seam over flutter_local_notifications (PLAN-007 D2); tests pass a fake.
class Notifications {
  const Notifications();

  static final _p = FlutterLocalNotificationsPlugin();
  static Future<bool?>? _ready;

  Future<AndroidFlutterLocalNotificationsPlugin?> _android() async {
    try {
      await (_ready ??= _p.initialize(
        settings: const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')),
      ));
    } catch (_) {
      _ready = null; // retry on the next run instead of failing forever (review W-2)
      rethrow;
    }
    return _p.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
  }

  Future<bool> canScheduleExact() async => await (await _android())?.canScheduleExactNotifications() ?? false;

  /// Pending alarms only: `cancelAll` would also dismiss a shown notification the user has not read yet.
  Future<void> cancelAll() async {
    await _android();
    await _p.cancelAllPendingNotifications();
  }

  // shortcut: Android keeps the channel name in the language of first creation;
  // call createNotificationChannel per run if anyone notices.
  Future<void> schedule(
    int id,
    DateTime at,
    String title,
    String body,
    String channelName, {
    required bool exact,
  }) async {
    await _android();
    // The plugin throws on a past instant; one prayer starting during the start chain must not drop the rest.
    if (!at.isAfter(DateTime.now())) return;
    await _p.zonedSchedule(
      id: id,
      title: title,
      body: body,
      // UTC keeps the exact instant without loading the tz database (D3).
      scheduledDate: tz.TZDateTime.from(at, tz.UTC),
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          'reminders',
          channelName,
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
      androidScheduleMode: exact ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }

  Future<bool> requestNotifications() async => await (await _android())?.requestNotificationsPermission() ?? false;

  Future<bool> requestExact() async => await (await _android())?.requestExactAlarmsPermission() ?? false;

  Future<bool> notificationsEnabled() async => await (await _android())?.areNotificationsEnabled() ?? true;

  // flutter_local_notifications has no open-settings call; geolocator opens the app's Android settings page.
  Future<bool> openSettings() => Geolocator.openAppSettings();
}

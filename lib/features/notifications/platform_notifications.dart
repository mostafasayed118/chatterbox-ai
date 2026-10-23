import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
// `timezone` is a transitive dependency of flutter_local_notifications and is
// required to build the plugin's TZDateTime. pubspec.yaml is owned elsewhere,
// so declaring it as a direct dependency is out of scope for this feature.
// ignore: depend_on_referenced_packages
import 'package:timezone/data/latest.dart' as tzdata;
// ignore: depend_on_referenced_packages
import 'package:timezone/timezone.dart' as tz;

/// The seam between the reminder feature and the notifications plugin.
///
/// Tests inject a fake so no platform channel is ever touched.
abstract class NotificationPlatform {
  Future<void> init({required String channelName});

  Future<bool> requestPermission();

  Future<void> scheduleDaily({
    required int hour,
    required int minute,
    required String title,
    required String body,
  });

  Future<void> cancel();

  bool get isSupported;
}

/// Real implementation backed by `flutter_local_notifications`.
///
/// Only Android and iOS are wired; every other platform reports unsupported
/// because the plugin has no web support and only partial desktop support.
class FlutterLocalNotificationsPlatform implements NotificationPlatform {
  FlutterLocalNotificationsPlatform({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const String _channelId = 'chat_reminder';
  static const int _reminderId = 1001;
  static const String _defaultChannelName = 'Chat reminders';

  final FlutterLocalNotificationsPlugin _plugin;
  String _channelName = _defaultChannelName;
  bool _timeZonesInitialised = false;

  @override
  bool get isSupported => !kIsWeb;

  @override
  Future<void> init({required String channelName}) async {
    if (!isSupported) return;
    _channelName = channelName;
    _ensureTimeZones();
    const AndroidInitializationSettings androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const DarwinInitializationSettings darwinSettings =
        DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        );
    await _plugin.initialize(
      const InitializationSettings(
        android: androidSettings,
        iOS: darwinSettings,
      ),
    );
    // The visible channel name is applied the first time Android creates the
    // channel. It is persisted per device and cannot be relied on to change
    // afterwards (the user may also rename it in the system settings), so a
    // locale change only affects the name on a fresh channel.
    await _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(
          AndroidNotificationChannel(
            _channelId,
            channelName,
            importance: Importance.defaultImportance,
          ),
        );
  }

  @override
  Future<bool> requestPermission() async {
    if (!isSupported) return false;
    if (defaultTargetPlatform == TargetPlatform.android) {
      final AndroidFlutterLocalNotificationsPlugin? android =
          _plugin
              .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin
              >();
      return await android?.requestNotificationsPermission() ?? false;
    }
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      final IOSFlutterLocalNotificationsPlugin? ios =
          _plugin
              .resolvePlatformSpecificImplementation<
                IOSFlutterLocalNotificationsPlugin
              >();
      return await ios?.requestPermissions(
            alert: true,
            badge: true,
            sound: true,
          ) ??
          false;
    }
    return false;
  }

  @override
  Future<void> scheduleDaily({
    required int hour,
    required int minute,
    required String title,
    required String body,
  }) async {
    if (!isSupported) return;
    _ensureTimeZones();
    final DateTime now = DateTime.now();
    DateTime next = DateTime(now.year, now.month, now.day, hour, minute);
    if (!next.isAfter(now)) {
      next = next.add(const Duration(days: 1));
    }
    // `tz.local` is UTC unless it is explicitly set, and setting it needs the
    // device's IANA zone (an extra package this feature may not add).
    // Converting the next local occurrence to an instant keeps the first fire
    // exact; the daily repeat follows UTC wall time, so a DST change can shift
    // it by the offset delta until the reminder is rescheduled.
    final tz.TZDateTime scheduled = tz.TZDateTime.from(next, tz.local);
    await _plugin.zonedSchedule(
      _reminderId,
      title,
      body,
      scheduled,
      NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          importance: Importance.defaultImportance,
        ),
      ),
      // Inexact on purpose: exact alarms require SCHEDULE_EXACT_ALARM and a
      // Play Store justification, which a daily reminder does not warrant.
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }

  @override
  Future<void> cancel() async {
    if (!isSupported) return;
    await _plugin.cancel(_reminderId);
  }

  void _ensureTimeZones() {
    if (_timeZonesInitialised) return;
    tzdata.initializeTimeZones();
    _timeZonesInitialised = true;
  }
}

final notificationPlatformProvider = Provider<NotificationPlatform>(
  (ref) => FlutterLocalNotificationsPlatform(),
);

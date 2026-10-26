import 'package:chat_ai_app/core/utils/debug_log.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// The seam between the reminder feature and the notifications plugin.
///
/// Tests inject a fake so no platform channel is ever touched.
abstract class NotificationPlatform {
  Future<void> init({required String channelName});

  Future<bool> requestPermission();

  /// The OS-level permission state, without prompting the user.
  ///
  /// Null means the platform could not answer; callers must not treat that as
  /// a confirmed denial.
  Future<bool?> checkPermission();

  /// Whether reminder id 1001 is currently registered with the OS.
  Future<bool> isReminderScheduled();

  Future<void> scheduleDaily({
    required int hour,
    required int minute,
    required String title,
    required String body,
  });

  /// Returns whether the reminder is now guaranteed to be gone.
  Future<bool> cancel();

  bool get isSupported;
}

/// Real implementation backed by `flutter_local_notifications`.
///
/// Android, iOS and macOS are wired. The web has no scheduling, the Linux
/// plugin has no scheduling, and Windows would need a major plugin upgrade, so
/// those platforms report unsupported.
class FlutterLocalNotificationsPlatform implements NotificationPlatform {
  FlutterLocalNotificationsPlatform({
    Future<String> Function()? timeZoneResolver,
    Future<List<PendingNotificationRequest>> Function()? pendingReader,
    Future<void> Function(int id)? cancelCall,
  }) : _timeZoneResolver = timeZoneResolver ?? _deviceTimeZone,
       _pendingReader = pendingReader,
       _cancelCall = cancelCall;

  static const String _channelId = 'chat_reminder';
  static const int _reminderId = 1001;
  static const String _defaultChannelName = 'Chat reminders';

  /// The timezone database is process-wide and only needed once a schedule is
  /// actually requested, so it is not part of the (lazy) startup path.
  static bool _timeZonesInitialised = false;

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  /// Resolves the device's IANA identifier. Injectable so tests never touch
  /// the FlutterTimezone method channel.
  final Future<String> Function() _timeZoneResolver;
  final Future<List<PendingNotificationRequest>> Function()? _pendingReader;
  final Future<void> Function(int id)? _cancelCall;

  String _channelName = _defaultChannelName;

  Future<List<PendingNotificationRequest>> _pending() =>
      _pendingReader?.call() ?? _plugin.pendingNotificationRequests();

  static Future<String> _deviceTimeZone() async {
    final TimezoneInfo info = await FlutterTimezone.getLocalTimezone();
    return info.identifier;
  }

  /// Whether [platform] can schedule reminders in this build.
  ///
  /// Extracted from [isSupported] so the web branch is testable in the VM.
  static bool supportsPlatform({
    required bool isWeb,
    required TargetPlatform platform,
  }) {
    if (isWeb) return false;
    return platform == TargetPlatform.android ||
        platform == TargetPlatform.iOS ||
        platform == TargetPlatform.macOS;
  }

  @override
  bool get isSupported =>
      supportsPlatform(isWeb: kIsWeb, platform: defaultTargetPlatform);

  @override
  Future<void> init({required String channelName}) async {
    if (!isSupported) return;
    _channelName = channelName;
    _ensureTimeZones();
    await _applyLocalTimeZone();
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
        macOS: darwinSettings,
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
    if (defaultTargetPlatform == TargetPlatform.macOS) {
      final MacOSFlutterLocalNotificationsPlugin? macos =
          _plugin
              .resolvePlatformSpecificImplementation<
                MacOSFlutterLocalNotificationsPlugin
              >();
      return await macos?.requestPermissions(
            alert: true,
            badge: true,
            sound: true,
          ) ??
          false;
    }
    return false;
  }

  @override
  Future<bool?> checkPermission() async {
    if (!isSupported) return false;
    if (defaultTargetPlatform == TargetPlatform.android) {
      final AndroidFlutterLocalNotificationsPlugin? android =
          _plugin
              .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin
              >();
      return await android?.areNotificationsEnabled();
    }
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      final IOSFlutterLocalNotificationsPlugin? ios =
          _plugin
              .resolvePlatformSpecificImplementation<
                IOSFlutterLocalNotificationsPlugin
              >();
      final NotificationsEnabledOptions? options =
          await ios?.checkPermissions();
      if (options == null) return null;
      // Provisional authorization also allows delivery on iOS 14+.
      return options.isEnabled || options.isProvisionalEnabled;
    }
    if (defaultTargetPlatform == TargetPlatform.macOS) {
      final MacOSFlutterLocalNotificationsPlugin? macos =
          _plugin
              .resolvePlatformSpecificImplementation<
                MacOSFlutterLocalNotificationsPlugin
              >();
      final NotificationsEnabledOptions? options =
          await macos?.checkPermissions();
      if (options == null) return null;
      return options.isEnabled || options.isProvisionalEnabled;
    }
    return false;
  }

  @override
  Future<bool> isReminderScheduled() async {
    if (!isSupported) return false;
    final List<PendingNotificationRequest> pending = await _pending();
    return pending.any(
      (PendingNotificationRequest request) => request.id == _reminderId,
    );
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
    // Resolve the device zone on every schedule: a zone change while the app
    // is running must not keep scheduling against the stale `tz.local` from
    // the last init.
    await _applyLocalTimeZone();
    final tz.TZDateTime scheduled = nextDailyOccurrence(
      location: tz.local,
      now: tz.TZDateTime.now(tz.local),
      hour: hour,
      minute: minute,
    );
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
        macOS: const DarwinNotificationDetails(),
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
  Future<bool> cancel() async {
    if (!isSupported) return false;
    try {
      await (_cancelCall?.call(_reminderId) ?? _plugin.cancel(_reminderId));
      // The channel call can succeed while the platform keeps the request.
      // Confirm with the pending list before allowing a durable OFF commit.
      final List<PendingNotificationRequest> pending = await _pending();
      return !pending.any(
        (PendingNotificationRequest request) => request.id == _reminderId,
      );
    } on Object {
      return false;
    }
  }

  /// Adopts the device zone so the calendar-day schedule keeps local wall time
  /// across DST changes. A failed lookup keeps the current location (UTC on a
  /// cold start) instead of failing initialisation.
  Future<void> _applyLocalTimeZone() async {
    try {
      final String identifier = await _timeZoneResolver();
      tz.setLocalLocation(tz.getLocation(identifier));
    } catch (error, stackTrace) {
      debugLog(
        'Local timezone lookup failed; keeping ${tz.local.name}',
        error,
        stackTrace,
      );
    }
  }

  static void _ensureTimeZones() {
    if (_timeZonesInitialised) return;
    tzdata.initializeTimeZones();
    _timeZonesInitialised = true;
  }
}

/// The next local wall-clock occurrence of [hour]:[minute].
///
/// Calendar-day arithmetic is intentional: adding 24 hours shifts the wall
/// time by the DST offset delta, while the daily repeat must stay at the same
/// local hour.
tz.TZDateTime nextDailyOccurrence({
  required tz.Location location,
  required tz.TZDateTime now,
  required int hour,
  required int minute,
}) {
  final tz.TZDateTime today = tz.TZDateTime(
    location,
    now.year,
    now.month,
    now.day,
    hour,
    minute,
  );
  if (today.isAfter(now)) return today;
  return tz.TZDateTime(
    location,
    now.year,
    now.month,
    now.day + 1,
    hour,
    minute,
  );
}

final notificationPlatformProvider = Provider<NotificationPlatform>(
  (ref) => FlutterLocalNotificationsPlatform(),
);

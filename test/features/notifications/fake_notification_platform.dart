import 'package:chat_ai_app/features/notifications/platform_notifications.dart';

class ScheduledReminder {
  const ScheduledReminder({
    required this.hour,
    required this.minute,
    required this.title,
    required this.body,
  });

  final int hour;
  final int minute;
  final String title;
  final String body;
}

/// Test double for [NotificationPlatform]. Optionally throws from every
/// method to prove the service never lets a platform failure escape.
class FakeNotificationPlatform implements NotificationPlatform {
  FakeNotificationPlatform({
    this.supported = true,
    this.permissionResult = true,
    this.failScheduling = false,
    this.throwOnEverything = false,
  });

  final bool supported;
  bool permissionResult;

  /// Rejects [scheduleDaily] without touching the platform, modelling an OS
  /// that refuses to register the alarm.
  bool failScheduling;
  bool throwOnEverything;

  int initCalls = 0;
  String? initialisedChannelName;
  int permissionRequests = 0;
  int cancelCalls = 0;
  final List<ScheduledReminder> scheduled = <ScheduledReminder>[];

  @override
  bool get isSupported => supported;

  void _maybeThrow() {
    if (throwOnEverything) {
      throw StateError('platform unavailable');
    }
  }

  @override
  Future<void> init({required String channelName}) async {
    _maybeThrow();
    initCalls++;
    initialisedChannelName = channelName;
  }

  @override
  Future<bool> requestPermission() async {
    _maybeThrow();
    permissionRequests++;
    return permissionResult;
  }

  @override
  Future<void> scheduleDaily({
    required int hour,
    required int minute,
    required String title,
    required String body,
  }) async {
    _maybeThrow();
    if (failScheduling) {
      throw StateError('scheduling unavailable');
    }
    scheduled.add(
      ScheduledReminder(hour: hour, minute: minute, title: title, body: body),
    );
  }

  @override
  Future<void> cancel() async {
    _maybeThrow();
    cancelCalls++;
  }
}

import 'dart:async';

import 'package:chat_ai_app/features/notifications/domain/ports/notification_platform.dart';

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
    this.permissionGranted = true,
    this.failScheduling = false,
    this.cancelResult = true,
    this.throwOnEverything = false,
    this.reminderScheduledOnOs = false,
  });

  final bool supported;

  /// Result of an explicit permission request.
  bool permissionResult;

  /// Result of checking the already-granted OS permission.
  bool? permissionGranted;

  /// Rejects [scheduleDaily] without touching the platform, modelling an OS
  /// that refuses to register the alarm.
  bool failScheduling;
  bool cancelResult;

  /// Makes only [cancel] throw, modelling a platform call that fails hard.
  bool throwOnCancel = false;

  /// Makes only [isReminderScheduled] throw, modelling a query whose answer is
  /// unknown rather than "no alarm".
  bool throwOnScheduledQuery = false;

  bool throwOnEverything;

  /// Whether the OS currently holds reminder id 1001. Scheduling sets it and a
  /// successful cancel clears it, mirroring the real plugin's pending list.
  bool reminderScheduledOnOs;

  /// Optional gate that holds [scheduleDaily] open, so a test can queue a
  /// second mutation behind an in-flight one.
  Completer<void>? scheduleGate;

  /// Ordered platform calls, for proving init happens before a permission
  /// request with the localised channel name.
  final List<String> events = <String>[];

  int initCalls = 0;
  String? initialisedChannelName;
  int permissionRequests = 0;
  int permissionChecks = 0;
  int scheduledChecks = 0;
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
    events.add('init:$channelName');
  }

  @override
  Future<bool> requestPermission() async {
    _maybeThrow();
    permissionRequests++;
    events.add('requestPermission');
    return permissionResult;
  }

  @override
  Future<bool?> checkPermission() async {
    _maybeThrow();
    permissionChecks++;
    events.add('checkPermission');
    return permissionGranted;
  }

  @override
  Future<bool> isReminderScheduled() async {
    if (throwOnScheduledQuery) {
      throw StateError('scheduled query unavailable');
    }
    _maybeThrow();
    scheduledChecks++;
    events.add('isReminderScheduled');
    return reminderScheduledOnOs;
  }

  @override
  Future<void> scheduleDaily({
    required int hour,
    required int minute,
    required String title,
    required String body,
  }) async {
    _maybeThrow();
    final Completer<void>? gate = scheduleGate;
    if (gate != null) await gate.future;
    if (failScheduling) {
      throw StateError('scheduling unavailable');
    }
    scheduled.add(
      ScheduledReminder(hour: hour, minute: minute, title: title, body: body),
    );
    reminderScheduledOnOs = true;
    events.add('schedule:$title|$body');
  }

  @override
  Future<bool> cancel() async {
    if (throwOnCancel) throw StateError('cancel unavailable');
    _maybeThrow();
    cancelCalls++;
    events.add('cancel');
    if (cancelResult) reminderScheduledOnOs = false;
    return cancelResult;
  }
}

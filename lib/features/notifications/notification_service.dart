import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'platform_notifications.dart';

/// Schedules the optional daily chat reminder.
///
/// Every public method is a hard no-op when the platform is unsupported
/// (web, desktop, widget tests without a plugin) and swallows platform
/// failures, so a missing plugin implementation can never fail the app or the
/// test suite.
class NotificationService {
  NotificationService({NotificationPlatform? platform})
    : _platform = platform ?? FlutterLocalNotificationsPlatform();

  /// Why a parameter: the channel name should be localised, but
  /// `AppLocalizations` needs a `BuildContext` and [init] is called from
  /// `main()` before any screen exists. Callers may pass a localised name;
  /// the English default is the safe fallback.
  static const String defaultChannelName = 'Chat reminders';

  final NotificationPlatform _platform;
  bool _initialised = false;
  String _channelName = defaultChannelName;

  bool get isSupported => !kIsWeb && _platform.isSupported;

  /// Initialises the plugin once. Safe (and cheap) to call repeatedly.
  ///
  /// A later call with a different [channelName] re-runs the platform
  /// initialisation so the localised name can reach the channel; Android
  /// only reliably applies a channel name when the channel is created.
  Future<void> init({String channelName = defaultChannelName}) async {
    if (!isSupported) return;
    if (_initialised && channelName == _channelName) return;
    try {
      await _platform.init(channelName: channelName);
      _initialised = true;
      _channelName = channelName;
    } catch (_) {
      // Missing plugin on an unsupported host: stay a no-op.
    }
  }

  /// Asks for the OS notification permission. Never requests at app launch;
  /// the reminder tile calls this only when the user turns the reminder on.
  Future<bool> requestPermission() async {
    if (!isSupported) return false;
    try {
      return await _platform.requestPermission();
    } catch (_) {
      return false;
    }
  }

  /// Returns false when nothing was scheduled, so the caller never claims the
  /// reminder is on while no alarm exists.
  Future<bool> scheduleDailyReminder({
    required int hour,
    required int minute,
    required String title,
    required String body,
  }) async {
    if (!isSupported) return false;
    try {
      await _platform.scheduleDaily(
        hour: hour,
        minute: minute,
        title: title,
        body: body,
      );
      return _platform.isSupported;
    } catch (_) {
      // Scheduling is best effort; a failure must not break the UI.
      return false;
    }
  }

  Future<void> cancelReminder() async {
    if (!isSupported) return;
    try {
      await _platform.cancel();
    } catch (_) {
      // Cancelling is best effort; a failure must not break the UI.
    }
  }
}

final notificationServiceProvider = Provider<NotificationService>(
  (ref) =>
      NotificationService(platform: ref.watch(notificationPlatformProvider)),
);

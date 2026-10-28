import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'platform_notifications.dart';

/// Schedules the optional daily chat reminder.
///
/// Every public method is a hard no-op when the platform is unsupported
/// (web, desktop, widget tests without a plugin) and swallows platform
/// failures, so a missing plugin implementation can never fail the app or the
/// test suite.
///
/// The platform is initialised lazily on first use: `main()` installs the
/// service without awaiting anything, and the plugin setup (notification
/// channel, timezone data) only runs when a reminder is actually scheduled.
class NotificationService {
  NotificationService({NotificationPlatform? platform})
    : _platform = platform ?? FlutterLocalNotificationsPlatform();

  /// Why a parameter: the channel name should be localised, but
  /// `AppLocalizations` needs a `BuildContext` and the service is created in
  /// `main()` before any screen exists. Callers may pass a localised name;
  /// the English default is the safe fallback.
  static const String defaultChannelName = 'Chat reminders';

  final NotificationPlatform _platform;

  /// The in-flight (or completed) platform initialisation, reused by every
  /// caller that asks for the same channel.
  Future<void>? _initFuture;

  String _channelName = defaultChannelName;

  /// Guards against a failed init clearing the cache of a newer one.
  int _initGeneration = 0;

  bool get isSupported => !kIsWeb && _platform.isSupported;

  /// Initialises the plugin once per channel name. Safe (and cheap) to call
  /// repeatedly and concurrently; callers share a single platform call.
  ///
  /// A later call with a different [channelName] re-runs the platform
  /// initialisation so the localised name can reach the channel; Android
  /// only reliably applies a channel name when the channel is created.
  Future<void> init({String channelName = defaultChannelName}) {
    if (!isSupported) return Future<void>.value();
    final existing = _initFuture;
    if (existing != null && channelName == _channelName) return existing;
    _channelName = channelName;
    final generation = ++_initGeneration;
    final future = _initialise(channelName, generation);
    _initFuture = future;
    return future;
  }

  Future<void> _initialise(String channelName, int generation) async {
    try {
      await _platform.init(channelName: channelName);
    } catch (_) {
      // Missing plugin on an unsupported host: stay a no-op and let a later
      // call retry instead of caching a permanently failed future.
      if (generation == _initGeneration) _initFuture = null;
    }
  }

  /// Asks for the OS notification permission. Never requests at app launch;
  /// the reminder tile calls this only when the user turns the reminder on.
  ///
  /// [channelName] is applied before the prompt, so the channel Android creates
  /// on the first prompt carries the localised name.
  Future<bool> requestPermission({String? channelName}) async {
    if (!isSupported) return false;
    await init(channelName: channelName ?? _channelName);
    try {
      return await _platform.requestPermission();
    } catch (_) {
      return false;
    }
  }

  /// Reads the OS permission state without prompting.
  ///
  /// Null means the platform call itself failed, so the permission state is
  /// unknown. Callers must not treat that as a confirmed denial: doing so
  /// could disarm a reminder the OS would still allow to fire.
  Future<bool?> checkPermissionOrNull() async {
    if (!isSupported) return false;
    await init(channelName: _channelName);
    try {
      return await _platform.checkPermission();
    } catch (_) {
      return null;
    }
  }

  /// Reads the OS permission state without prompting; false when unavailable.
  Future<bool> checkPermission() async =>
      await checkPermissionOrNull() ?? false;

  /// Whether reminder id 1001 is registered with the OS right now.
  ///
  /// Null means the platform call itself failed, so the OS state is unknown.
  /// Callers must not treat that as "no alarm": doing so would disarm a
  /// reminder the OS may still hold.
  Future<bool?> isReminderScheduled() async {
    if (!isSupported) return false;
    await init(channelName: _channelName);
    try {
      return await _platform.isReminderScheduled();
    } catch (_) {
      return null;
    }
  }

  /// Returns false when nothing was scheduled, so the caller never claims the
  /// reminder is on while no alarm exists.
  ///
  /// The plugin's `zonedSchedule` has no boolean result, so a completed call
  /// that did not throw is the only success signal the platform exposes.
  Future<bool> scheduleDailyReminder({
    required int hour,
    required int minute,
    required String title,
    required String body,
  }) async {
    if (!isSupported) return false;
    await init(channelName: _channelName);
    try {
      await _platform.scheduleDaily(
        hour: hour,
        minute: minute,
        title: title,
        body: body,
      );
      return true;
    } catch (_) {
      // Scheduling is best effort; a failure must not break the UI.
      return false;
    }
  }

  /// Returns whether the reminder is guaranteed to be cancelled.
  ///
  /// An unsupported platform has nothing scheduled, so it counts as success.
  Future<bool> cancelReminder() async {
    if (!isSupported) return true;
    await init(channelName: _channelName);
    try {
      return await _platform.cancel();
    } catch (_) {
      // Cancelling is best effort; the caller must not claim it succeeded.
      return false;
    }
  }
}

final notificationServiceProvider = Provider<NotificationService>(
  (ref) =>
      NotificationService(platform: ref.watch(notificationPlatformProvider)),
);

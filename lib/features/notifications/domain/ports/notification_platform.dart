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

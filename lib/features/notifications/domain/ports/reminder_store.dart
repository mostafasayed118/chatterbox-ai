import 'package:chat_ai_app/features/notifications/domain/entities/reminder_settings.dart';

/// Storage boundary for the reminder feature, so the notifier never touches
/// raw preferences.
abstract class ReminderStore {
  /// Preferences key holding whether the reminder is enabled.
  static const String enabledKey = 'notifications.reminder_enabled';

  /// Preferences key holding the reminder time as one atomic `H:m` value.
  static const String timeKey = 'notifications.reminder_time';

  /// Legacy preferences key holding the reminder hour on its own.
  ///
  /// Only read, never written: [timeKey] replaced it so a crash cannot leave a
  /// mixed hour/minute pair behind.
  static const String hourKey = 'notifications.reminder_hour';

  /// Legacy preferences key holding the reminder minute on its own.
  static const String minuteKey = 'notifications.reminder_minute';

  /// Preferences key holding the language of the scheduled copy.
  static const String languageKey = 'notifications.reminder_language';

  /// Preferences key holding the content fingerprint of the scheduled copy.
  static const String copyKey = 'notifications.reminder_copy';

  /// Preferences key marking an alarm that outlived a failed enabled-write.
  static const String cleanupKey = 'notifications.reminder_cleanup_pending';

  ReminderSnapshot read();

  /// Each mutator returns whether the durable write was confirmed. A refused
  /// or throwing platform write must report false, never a silent success.
  Future<bool> setEnabled(bool value);

  Future<bool> setTime(int hour, int minute);

  Future<bool> setLanguage(String code);

  Future<bool> setCopyFingerprint(String fingerprint);

  /// Marks (or clears) an armed alarm whose enabled-write failed, so a later
  /// reconcile can disarm it even when the persisted enabled flag is false.
  Future<bool> setCleanupPending(bool value);
}

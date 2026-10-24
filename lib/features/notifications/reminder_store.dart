import 'package:chat_ai_app/core/storage/storage_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persisted values of the optional daily reminder.
///
/// A null [hour], [minute] or [languageCode] means the value was never stored;
/// the notifier owns the defaults and the localization policy.
class ReminderSnapshot {
  const ReminderSnapshot({
    required this.enabled,
    this.hour,
    this.minute,
    this.languageCode,
  });

  final bool enabled;
  final int? hour;
  final int? minute;
  final String? languageCode;
}

/// Storage boundary for the reminder feature, so the notifier never touches
/// raw preferences.
abstract class ReminderStore {
  /// Preferences key holding whether the reminder is enabled.
  static const String enabledKey = 'notifications.reminder_enabled';

  /// Preferences key holding the reminder hour.
  static const String hourKey = 'notifications.reminder_hour';

  /// Preferences key holding the reminder minute.
  static const String minuteKey = 'notifications.reminder_minute';

  /// Preferences key holding the language of the scheduled copy.
  static const String languageKey = 'notifications.reminder_language';

  ReminderSnapshot read();

  Future<void> setEnabled(bool value);

  Future<void> setTime(int hour, int minute);

  Future<void> setLanguage(String code);
}

class PrefsReminderStore implements ReminderStore {
  PrefsReminderStore(this._prefs);

  final SharedPreferences _prefs;

  @override
  ReminderSnapshot read() {
    return ReminderSnapshot(
      enabled: _prefs.getBool(ReminderStore.enabledKey) ?? false,
      hour: _prefs.getInt(ReminderStore.hourKey),
      minute: _prefs.getInt(ReminderStore.minuteKey),
      languageCode: _prefs.getString(ReminderStore.languageKey),
    );
  }

  @override
  Future<void> setEnabled(bool value) async {
    await _prefs.setBool(ReminderStore.enabledKey, value);
  }

  @override
  Future<void> setTime(int hour, int minute) async {
    await _prefs.setInt(ReminderStore.hourKey, hour);
    await _prefs.setInt(ReminderStore.minuteKey, minute);
  }

  @override
  Future<void> setLanguage(String code) async {
    await _prefs.setString(ReminderStore.languageKey, code);
  }
}

final reminderStoreProvider = Provider<ReminderStore>(
  (ref) => PrefsReminderStore(ref.watch(sharedPreferencesProvider)),
);

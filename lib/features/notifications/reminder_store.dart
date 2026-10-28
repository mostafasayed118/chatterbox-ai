import 'package:chat_ai_app/core/presentation/providers/storage_providers.dart';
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
    this.copyFingerprint,
    this.cleanupPending = false,
  });

  final bool enabled;
  final int? hour;
  final int? minute;
  final String? languageCode;

  /// Content fingerprint of the scheduled title/body, so opening settings can
  /// refresh copy that changed without a language change.
  final String? copyFingerprint;

  /// True when a scheduled alarm may still be armed but the durable "enabled"
  /// write never landed, so a restart must disarm it before trusting "off".
  final bool cleanupPending;
}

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

class PrefsReminderStore implements ReminderStore {
  PrefsReminderStore(this._prefs);

  final SharedPreferences _prefs;

  @override
  ReminderSnapshot read() {
    final List<int>? atomic = _parseTime(
      _prefs.getString(ReminderStore.timeKey),
    );
    int? hour = atomic?[0];
    int? minute = atomic?[1];
    if (atomic == null) {
      final int? legacyHour = _prefs.getInt(ReminderStore.hourKey);
      final int? legacyMinute = _prefs.getInt(ReminderStore.minuteKey);
      if (_isValidTime(legacyHour, legacyMinute)) {
        hour = legacyHour;
        minute = legacyMinute;
      }
    }
    return ReminderSnapshot(
      enabled: _prefs.getBool(ReminderStore.enabledKey) ?? false,
      hour: hour,
      minute: minute,
      languageCode: _prefs.getString(ReminderStore.languageKey),
      copyFingerprint: _prefs.getString(ReminderStore.copyKey),
      cleanupPending: _prefs.getBool(ReminderStore.cleanupKey) ?? false,
    );
  }

  @override
  Future<bool> setEnabled(bool value) => _write(() {
    return _prefs.setBool(ReminderStore.enabledKey, value);
  });

  @override
  Future<bool> setTime(int hour, int minute) => _write(() {
    return _prefs.setString(ReminderStore.timeKey, '$hour:$minute');
  });

  static List<int>? _parseTime(String? raw) {
    if (raw == null) return null;
    final List<String> parts = raw.split(':');
    if (parts.length != 2) return null;
    final int? hour = int.tryParse(parts[0]);
    final int? minute = int.tryParse(parts[1]);
    if (!_isValidTime(hour, minute)) return null;
    return <int>[hour!, minute!];
  }

  static bool _isValidTime(int? hour, int? minute) {
    if (hour == null || minute == null) return false;
    return hour >= 0 && hour <= 23 && minute >= 0 && minute <= 59;
  }

  @override
  Future<bool> setLanguage(String code) => _write(() {
    return _prefs.setString(ReminderStore.languageKey, code);
  });

  @override
  Future<bool> setCopyFingerprint(String fingerprint) => _write(() {
    return _prefs.setString(ReminderStore.copyKey, fingerprint);
  });

  @override
  Future<bool> setCleanupPending(bool value) => _write(() {
    return _prefs.setBool(ReminderStore.cleanupKey, value);
  });

  /// A throwing platform channel is a failed write, not a successful one.
  static Future<bool> _write(Future<bool> Function() write) async {
    try {
      return await write();
    } on Object {
      return false;
    }
  }
}

final reminderStoreProvider = Provider<ReminderStore>(
  (ref) => PrefsReminderStore(ref.watch(sharedPreferencesProvider)),
);

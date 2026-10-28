import 'package:chat_ai_app/features/notifications/domain/entities/reminder_settings.dart';
import 'package:chat_ai_app/features/notifications/domain/ports/reminder_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

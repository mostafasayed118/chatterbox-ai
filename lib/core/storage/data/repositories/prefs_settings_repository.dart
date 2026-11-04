import 'dart:convert';

import 'package:chat_ai_app/core/storage/domain/settings_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A settings store used on web and whenever Drift is not the active store.
final class PrefsSettingsRepository implements SettingsRepository {
  const PrefsSettingsRepository(this._preferences);

  static const String prefix = 'settings.';

  final SharedPreferences _preferences;

  @override
  Future<Map<String, Object?>> loadAll() async {
    final values = <String, Object?>{};
    for (final key in _preferences.getKeys().toList()) {
      if (!key.startsWith(prefix)) continue;
      final raw = _preferences.getString(key);
      if (raw == null) continue;
      try {
        values[key.substring(prefix.length)] = jsonDecode(raw);
      } on FormatException {
        // One corrupt row must not hide the rest.
      }
    }
    return values;
  }

  @override
  Future<void> put(String key, Object? value) async {
    final saved = await _preferences.setString(
      '$prefix$key',
      jsonEncode(value),
    );
    if (!saved) throw StateError('Could not persist settings key $key.');
  }

  @override
  Future<void> putAll(Map<String, Object?> values) async {
    for (final entry in values.entries) {
      await put(entry.key, entry.value);
    }
  }

  @override
  Future<void> remove(String key) async {
    final removed = await _preferences.remove('$prefix$key');
    if (!removed) throw StateError('Could not remove settings key $key.');
  }

  @override
  Future<void> clear() async {
    for (final key in _preferences.getKeys().toList()) {
      if (!key.startsWith(prefix)) continue;
      await _preferences.remove(key);
    }
  }
}

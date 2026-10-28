import 'package:chat_ai_app/core/data/keys/secure_key_store.dart';
import 'package:chat_ai_app/core/domain/ports/api_key_preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Checked preference operations for the API-key lifecycle.
///
/// [SharedPreferences] keeps its in-memory cache up to date even when the
/// platform write fails, so the returned bool is the only failure signal. Each
/// write here is confirmed by reading the value back before reporting success.
class KeyPreferences implements ApiKeyPreferences {
  const KeyPreferences(this._preferences);

  final SharedPreferences _preferences;

  /// The plaintext legacy copy, or null when absent or the wrong type.
  String? get legacyKey {
    final Object? value = _preferences.get(SecureKeyStore.legacyPreferencesKey);
    return value is String ? value : null;
  }

  /// Whether the user's removal decision is recorded.
  bool get removalTombstone {
    final Object? value = _preferences.get(
      SecureKeyStore.clearedPreferencesKey,
    );
    return value is bool && value;
  }

  /// Records that the user removed the key.
  @override
  Future<bool> writeRemovalTombstone() async {
    final bool accepted = await _preferences.setBool(
      SecureKeyStore.clearedPreferencesKey,
      true,
    );
    return accepted && removalTombstone;
  }

  /// Clears the removal tombstone after a verified secure save.
  ///
  /// A failed `remove` is retried as an explicit `false`, which boot treats
  /// the same way, so one unsupported operation cannot make the next launch
  /// ignore a key that was just saved.
  @override
  Future<bool> clearRemovalTombstone() async {
    final bool removed = await _preferences.remove(
      SecureKeyStore.clearedPreferencesKey,
    );
    if (removed && !removalTombstone) return true;
    final bool written = await _preferences.setBool(
      SecureKeyStore.clearedPreferencesKey,
      false,
    );
    return written && !removalTombstone;
  }

  /// Removes the plaintext legacy copy.
  @override
  Future<bool> removeLegacyKey() async {
    final bool removed = await _preferences.remove(
      SecureKeyStore.legacyPreferencesKey,
    );
    return removed && legacyKey == null;
  }
}

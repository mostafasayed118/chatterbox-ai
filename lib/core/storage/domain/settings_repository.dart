/// JSON-encoded application settings.
abstract interface class SettingsRepository {
  Future<Map<String, Object?>> loadAll();

  Future<void> put(String key, Object? value);

  Future<void> putAll(Map<String, Object?> values);

  Future<void> remove(String key);

  Future<void> clear();
}

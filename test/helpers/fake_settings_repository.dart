import 'package:chat_ai_app/core/storage/domain/settings_repository.dart';

/// In-memory [SettingsRepository] for tests that need a specific setting.
class FakeSettingsRepository implements SettingsRepository {
  FakeSettingsRepository([Map<String, Object?>? values])
    : values = values ?? <String, Object?>{};

  final Map<String, Object?> values;
  bool failWrites = false;

  @override
  Future<Map<String, Object?>> loadAll() async =>
      Map<String, Object?>.of(values);

  @override
  Future<void> put(String key, Object? value) async {
    if (failWrites) throw StateError('write failed');
    values[key] = value;
  }

  @override
  Future<void> putAll(Map<String, Object?> batch) async {
    for (final entry in batch.entries) {
      await put(entry.key, entry.value);
    }
  }

  @override
  Future<void> remove(String key) async {
    values.remove(key);
  }

  @override
  Future<void> clear() async {
    values.clear();
  }
}

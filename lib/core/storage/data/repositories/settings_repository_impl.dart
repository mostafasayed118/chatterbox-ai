import 'dart:convert';

import 'package:chat_ai_app/core/storage/data/database/app_database.dart' as db;
import 'package:chat_ai_app/core/storage/domain/settings_repository.dart';
import 'package:chat_ai_app/core/utils/debug_log.dart';

/// Drift-backed settings store. Each row is one key and one JSON value.
final class SettingsRepositoryImpl implements SettingsRepository {
  const SettingsRepositoryImpl(this._db);

  final db.AppDatabase _db;

  @override
  Future<Map<String, Object?>> loadAll() async {
    final rows = await _db.select(_db.settingsEntries).get();
    final values = <String, Object?>{};
    for (final row in rows) {
      try {
        values[row.settingKey] = jsonDecode(row.value);
      } on FormatException {
        debugLog('settings: skipping invalid JSON for ${row.settingKey}');
      }
    }
    return values;
  }

  @override
  Future<void> put(String key, Object? value) async {
    await _db
        .into(_db.settingsEntries)
        .insertOnConflictUpdate(
          db.SettingsEntriesCompanion.insert(
            settingKey: key,
            value: jsonEncode(value),
          ),
        );
  }

  @override
  Future<void> putAll(Map<String, Object?> values) async {
    await _db.transaction(() async {
      for (final entry in values.entries) {
        await put(entry.key, entry.value);
      }
    });
  }

  @override
  Future<void> remove(String key) async {
    await (_db.delete(_db.settingsEntries)
      ..where((t) => t.settingKey.equals(key))).go();
  }

  @override
  Future<void> clear() async {
    await _db.delete(_db.settingsEntries).go();
  }
}

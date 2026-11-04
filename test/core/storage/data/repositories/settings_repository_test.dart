import 'package:chat_ai_app/core/storage/data/database/app_database.dart'
    as sql;
import 'package:chat_ai_app/core/storage/data/repositories/settings_repository_impl.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/sqlite_test_bootstrap.dart';

void main() {
  setUpAll(configureSqliteForTests);

  test('loadAll starts empty', () async {
    final db = sql.AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = SettingsRepositoryImpl(db);
    expect(await repo.loadAll(), isEmpty);
  });

  test('put and load round-trip every JSON value', () async {
    final db = sql.AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = SettingsRepositoryImpl(db);

    await repo.put('text', 'مرحبا');
    await repo.put('count', 4);
    await repo.put('enabled', true);
    await repo.put('list', <Object?>[1, 'two']);
    await repo.put('map', <String, Object?>{'a': 1});

    final values = await repo.loadAll();
    expect(values['text'], 'مرحبا');
    expect(values['count'], 4);
    expect(values['enabled'], true);
    expect(values['list'], <Object?>[1, 'two']);
    expect(values['map'], <String, Object?>{'a': 1});
  });

  test('put overwrites and putAll writes a batch', () async {
    final db = sql.AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = SettingsRepositoryImpl(db);

    await repo.put('a', 1);
    await repo.put('a', 2);
    await repo.putAll(<String, Object?>{'b': 3, 'c': 4});

    final values = await repo.loadAll();
    expect(values['a'], 2);
    expect(values['b'], 3);
    expect(values['c'], 4);
  });

  test('remove and clear delete keys', () async {
    final db = sql.AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = SettingsRepositoryImpl(db);

    await repo.putAll(<String, Object?>{'a': 1, 'b': 2});
    await repo.remove('a');
    expect((await repo.loadAll()).keys, <String>['b']);
    await repo.clear();
    expect(await repo.loadAll(), isEmpty);
  });

  test('an invalid stored row is skipped without losing the rest', () async {
    final db = sql.AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = SettingsRepositoryImpl(db);

    await repo.put('good', 1);
    await db
        .into(db.settingsEntries)
        .insert(
          const sql.SettingsEntriesCompanion(
            settingKey: Value<String>('broken'),
            value: Value<String>('{not json'),
          ),
        );

    final values = await repo.loadAll();
    expect(values['good'], 1);
    expect(values.containsKey('broken'), isFalse);
  });
}

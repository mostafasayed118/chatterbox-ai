import 'package:chat_ai_app/core/storage/data/database/app_database.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/sqlite_test_bootstrap.dart';

void main() {
  setUpAll(configureSqliteForTests);

  test('schema v1 stores and reads a conversation row', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    await db
        .into(db.conversations)
        .insert(
          ConversationsCompanion.insert(
            id: 'c1',
            titleCipher: 'cipher',
            createdAt: 1,
            updatedAt: 2,
          ),
        );

    final row = await db.select(db.conversations).getSingle();
    expect(row.id, 'c1');
    expect(row.messageCount, 0);
  });

  test('foreign keys cascade from a conversation to its messages', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await db
        .into(db.conversations)
        .insert(
          ConversationsCompanion.insert(
            id: 'c1',
            titleCipher: 'cipher',
            createdAt: 1,
            updatedAt: 2,
          ),
        );
    await db
        .into(db.messages)
        .insert(
          MessagesCompanion.insert(
            id: 'm1',
            conversationId: 'c1',
            seq: 1,
            role: 'user',
            textCipher: 'cipher',
            createdAt: 3,
          ),
        );
    await (db.delete(db.conversations)..where((t) => t.id.equals('c1'))).go();
    expect(await db.select(db.messages).get(), isEmpty);
  });
}

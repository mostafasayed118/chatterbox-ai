import 'dart:io';

import 'package:chat_ai_app/core/storage/data/database/app_database.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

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

  test('a v1 database upgrades and gains the provenance column', () async {
    final Directory dir = await Directory.systemTemp.createTemp(
      'chatterbox_v1_',
    );
    addTearDown(() => dir.delete(recursive: true));
    final File file = File('${dir.path}/app.sqlite');
    final Database raw = sqlite3.open(file.path);
    raw.execute('''
      CREATE TABLE attachments (
        id TEXT NOT NULL PRIMARY KEY,
        message_id TEXT NOT NULL,
        kind TEXT NOT NULL,
        mime TEXT NOT NULL,
        name TEXT NOT NULL,
        size_bytes INTEGER NOT NULL,
        encrypted_path TEXT,
        encrypted_blob BLOB,
        encrypted_derived TEXT,
        width INTEGER,
        height INTEGER,
        duration_ms INTEGER,
        sha256 TEXT NOT NULL
      )
    ''');
    raw.execute('PRAGMA user_version = 1');
    raw.close();

    final db = AppDatabase(NativeDatabase(file));
    addTearDown(db.close);
    await db
        .into(db.attachments)
        .insert(
          AttachmentsCompanion.insert(
            id: 'a1',
            messageId: 'm1',
            kind: 'text',
            mime: 'text/plain',
            name: 'notes.txt',
            sizeBytes: 1,
            sha256: 'h',
            provenance: const Value<String?>('native'),
          ),
        );

    expect((await db.select(db.attachments).getSingle()).provenance, 'native');
  });
}

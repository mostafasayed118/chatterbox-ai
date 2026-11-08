import 'dart:convert';
import 'dart:typed_data';

import 'package:chat_ai_app/core/data/crypto/conversation_cipher.dart';
import 'package:chat_ai_app/core/storage/data/crypto/field_cipher_impl.dart';
import 'package:chat_ai_app/core/storage/data/database/app_database.dart'
    as sql;
import 'package:chat_ai_app/features/chat/data/datasources/conversation_key_verifier_impl.dart';
import 'package:chat_ai_app/features/chat/data/migration/legacy_migration_service.dart';
import 'package:chat_ai_app/features/chat/data/repositories/conversation_repository_impl.dart';
import 'package:chat_ai_app/features/chat/domain/ports/conversation_store.dart';
import 'package:chat_ai_app/features/chat/domain/ports/migration_service.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../support/sqlite_test_bootstrap.dart';

Uint8List _key() => Uint8List.fromList(<int>[for (var i = 0; i < 32; i++) i]);

Conversation _conv(
  String id, {
  int updatedAtMs = 100,
  String? title,
  List<Message>? messages,
}) => Conversation(
  id: id,
  title: title,
  updatedAtMs: updatedAtMs,
  messages:
      messages ?? <Message>[Message(text: 'text $id', role: MessageRole.user)],
);

LegacyMigrationService _service(
  SharedPreferences prefs,
  sql.AppDatabase db, {
  int batchSize = 50,
  Future<void> Function(List<Conversation>)? batchWriter,
}) => LegacyMigrationService(
  prefs: prefs,
  database: db,
  cipher: ConversationCipher(_key()),
  fieldCipher: FieldCipherImpl(_key()),
  batchSize: batchSize,
  batchWriter: batchWriter,
);

Future<int> _conversationCount(sql.AppDatabase db) async =>
    (await db.select(db.conversations).get()).length;

Future<String?> _meta(sql.AppDatabase db, String key) async {
  final row =
      await (db.select(db.metaEntries)
        ..where((t) => t.metaKey.equals(key))).getSingleOrNull();
  return row?.value;
}

void main() {
  setUpAll(configureSqliteForTests);

  test('migrates the legacy array, active id and backups', () async {
    final c1 = _conv('c1', title: 'One', updatedAtMs: 100);
    final c2 = _conv('c2', title: 'Two', updatedAtMs: 200);
    SharedPreferences.setMockInitialValues(<String, Object>{
      'chat.conversations': jsonEncode(<Object?>[c1.toJson(), c2.toJson()]),
      'chat.active_conversation_id': 'c2',
    });
    final prefs = await SharedPreferences.getInstance();
    final db = sql.AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    final result = await _service(prefs, db).run();

    expect(result.status, MigrationStatus.success);
    expect(result.migrated, 2);
    expect(await _conversationCount(db), 2);
    expect(await _meta(db, 'active_conversation_id'), 'c2');
    expect(await db.select(db.legacyBackups).get(), hasLength(2));
    expect(prefs.containsKey('chat.conversations'), isFalse);
    expect(prefs.containsKey('chat.active_conversation_id'), isFalse);

    final keyCheck = prefs.getString(ConversationStore.keyCheckKey);
    expect(keyCheck, isNotNull);
    expect(
      ConversationCipher(_key()).decryptRecord(keyCheck!),
      ConversationStore.keyCheckPlaintext,
    );
    expect(conversationKeyOpens(prefs, _key()), isTrue);
    expect(
      conversationKeyOpens(
        prefs,
        Uint8List.fromList(<int>[for (var i = 0; i < 32; i++) 255 - i]),
      ),
      isFalse,
    );
  });

  test('a string-encoded id index migrates instead of aborting boot', () async {
    final cipher = ConversationCipher(_key());
    final conversation = _conv('c1', title: 'One');
    SharedPreferences.setMockInitialValues(<String, Object>{
      // Older builds wrote these as JSON strings, not StringLists.
      'chat.conversation_ids': jsonEncode(<String>['c1']),
      'chat.deleted_conversation_ids': jsonEncode(<String>['c0']),
      'chat.conversation.c1': cipher.encrypt(jsonEncode(conversation.toJson())),
    });
    final prefs = await SharedPreferences.getInstance();
    final db = sql.AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    final result = await _service(prefs, db).run();

    expect(result.status, MigrationStatus.success);
    expect(await _conversationCount(db), 1);
    expect(prefs.containsKey('chat.conversation_ids'), isFalse);
    expect(prefs.containsKey('chat.conversation.c1'), isFalse);
  });

  test('a tombstoned thread is not imported', () async {
    final cipher = ConversationCipher(_key());
    final conversation = _conv('c1');
    SharedPreferences.setMockInitialValues(<String, Object>{
      'chat.conversation_ids': <String>['c1'],
      'chat.conversation.c1': cipher.encrypt(jsonEncode(conversation.toJson())),
      'chat.deleted_conversation_ids': <String>['c1'],
    });
    final prefs = await SharedPreferences.getInstance();
    final db = sql.AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    final result = await _service(prefs, db).run();

    expect(result.status, MigrationStatus.success);
    expect(await _conversationCount(db), 0);
    expect(prefs.containsKey('chat.conversation.c1'), isFalse);
    expect(prefs.containsKey('chat.deleted_conversation_ids'), isFalse);
  });

  test('a message dropped by the parser fails the run', () async {
    final cipher = ConversationCipher(_key());
    final raw = _conv('c1').toJson();
    raw['messages'] = <Object?>[
      <String, Object?>{'text': 'good', 'role': 'user'},
      <String, Object?>{'text': 42, 'role': 'user'},
    ];
    SharedPreferences.setMockInitialValues(<String, Object>{
      'chat.conversation_ids': <String>['c1'],
      'chat.conversation.c1': cipher.encrypt(jsonEncode(raw)),
    });
    final prefs = await SharedPreferences.getInstance();
    final db = sql.AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    final result = await _service(prefs, db).run();

    expect(result.status, MigrationStatus.failed);
    expect(result.error, contains('c1'));
    expect(await _conversationCount(db), 0);
    expect(prefs.containsKey('chat.conversation.c1'), isTrue);
  });

  test('migrates per-thread v2 envelopes', () async {
    final cipher = ConversationCipher(_key());
    final conversation = _conv('c1', title: 'Encrypted');
    final raw = cipher.encrypt(jsonEncode(conversation.toJson()));
    SharedPreferences.setMockInitialValues(<String, Object>{
      'chat.conversation_ids': <String>['c1'],
      'chat.conversation.c1': raw,
    });
    final prefs = await SharedPreferences.getInstance();
    final db = sql.AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    final result = await _service(prefs, db).run();

    expect(result.status, MigrationStatus.success);
    final loaded = await ConversationRepositoryImpl(
      database: db,
      cipher: FieldCipherImpl(_key()),
    ).load('c1');
    expect(loaded!.title, 'Encrypted');
    expect(loaded.messages.single.text, 'text c1');
  });

  test('the newer duplicate wins', () async {
    final cipher = ConversationCipher(_key());
    final older = _conv('c1', title: 'Old', updatedAtMs: 100);
    final newer = _conv('c1', title: 'New', updatedAtMs: 200);
    SharedPreferences.setMockInitialValues(<String, Object>{
      'chat.conversations': jsonEncode(<Object?>[older.toJson()]),
      'chat.conversation_ids': <String>['c1'],
      'chat.conversation.c1': cipher.encrypt(jsonEncode(newer.toJson())),
    });
    final prefs = await SharedPreferences.getInstance();
    final db = sql.AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    final result = await _service(prefs, db).run();

    expect(result.status, MigrationStatus.success);
    final loaded = await ConversationRepositoryImpl(
      database: db,
      cipher: FieldCipherImpl(_key()),
    ).load('c1');
    expect(loaded!.title, 'New');
    expect(loaded.updatedAtMs, 200);
  });

  test('a corrupt record fails the run and keeps every legacy key', () async {
    final cipher = ConversationCipher(_key());
    final good = _conv('c1', title: 'Good');
    const badRaw = '{"v":2,"alg":"A256GCM","n":"AAAA","c":"AAAA"}';
    SharedPreferences.setMockInitialValues(<String, Object>{
      'chat.conversation_ids': <String>['c1', 'c2'],
      'chat.conversation.c1': cipher.encrypt(jsonEncode(good.toJson())),
      'chat.conversation.c2': badRaw,
    });
    final prefs = await SharedPreferences.getInstance();
    final db = sql.AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    final result = await _service(prefs, db).run();

    expect(result.status, MigrationStatus.failed);
    expect(result.migrated, 1);
    expect(result.error, contains('c2'));
    expect(await _conversationCount(db), 1);
    expect(prefs.containsKey('chat.conversation.c1'), isTrue);
    expect(prefs.containsKey('chat.conversation.c2'), isTrue);
    expect(prefs.containsKey('chat.conversation_ids'), isTrue);
  });

  test('an interrupted batch resumes without duplicates', () async {
    final cipher = ConversationCipher(_key());
    final conversations = <Conversation>[
      for (var i = 0; i < 3; i++) _conv('c$i', title: 'T$i', updatedAtMs: i),
    ];
    SharedPreferences.setMockInitialValues(<String, Object>{
      'chat.conversation_ids': <String>['c0', 'c1', 'c2'],
      for (final conversation in conversations)
        'chat.conversation.${conversation.id}': cipher.encrypt(
          jsonEncode(conversation.toJson()),
        ),
    });
    final prefs = await SharedPreferences.getInstance();
    final db = sql.AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    final writerRepo = ConversationRepositoryImpl(
      database: db,
      cipher: FieldCipherImpl(_key()),
    );
    var calls = 0;
    final interrupted =
        await _service(
          prefs,
          db,
          batchSize: 2,
          batchWriter: (List<Conversation> batch) async {
            calls++;
            if (calls == 2) throw StateError('db down');
            for (final conversation in batch) {
              await writerRepo.save(conversation);
            }
          },
        ).run();

    expect(interrupted.status, MigrationStatus.failed);
    expect(await _conversationCount(db), 2);
    expect(prefs.containsKey('chat.conversation_ids'), isTrue);

    final resumed = await _service(prefs, db, batchSize: 2).run();
    expect(resumed.status, MigrationStatus.success);
    expect(resumed.skipped, 2);
    expect(await _conversationCount(db), 3);
    expect(prefs.containsKey('chat.conversation_ids'), isFalse);
  });

  test('a completed migration reports notNeeded on rerun', () async {
    final conversation = _conv('c1');
    SharedPreferences.setMockInitialValues(<String, Object>{
      'chat.conversations': jsonEncode(<Object?>[conversation.toJson()]),
    });
    final prefs = await SharedPreferences.getInstance();
    final db = sql.AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    expect((await _service(prefs, db).run()).status, MigrationStatus.success);
    expect(await db.select(db.legacyBackups).get(), hasLength(1));
    final rerun = await _service(prefs, db).run();
    expect(rerun.status, MigrationStatus.notNeeded);
    expect(await _conversationCount(db), 1);
    expect(await db.select(db.legacyBackups).get(), hasLength(1));
    await _service(prefs, db).run();
    await _service(prefs, db).run();
    expect(await db.select(db.legacyBackups).get(), isEmpty);
  });
}

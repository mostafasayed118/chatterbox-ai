import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:chat_ai_app/app/bootstrap/bootstrap.dart';
import 'package:chat_ai_app/app/di/core_flags.dart';
import 'package:chat_ai_app/app/di/repository_conversation_store.dart';
import 'package:chat_ai_app/core/data/crypto/conversation_cipher.dart';
import 'package:chat_ai_app/core/data/keys/memory_key_store.dart';
import 'package:chat_ai_app/core/storage/data/crypto/field_cipher_impl.dart';
import 'package:chat_ai_app/core/storage/data/database/app_database.dart'
    as sql;
import 'package:chat_ai_app/features/chat/data/repositories/conversation_repository_impl.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/initial_chat_snapshot.dart';
import 'package:drift/drift.dart' show QueryExecutor;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/sqlite_test_bootstrap.dart';

Uint8List _key() => Uint8List.fromList(<int>[for (var i = 0; i < 32; i++) i]);

void main() {
  setUpAll(configureSqliteForTests);

  test('the new storage branch migrates and seeds the bridge', () async {
    const conversation = Conversation(
      id: 'c1',
      title: 'Booted',
      messages: <Message>[Message(text: 'hello', role: MessageRole.user)],
      updatedAtMs: 100,
    );
    SharedPreferences.setMockInitialValues(<String, Object>{
      'chat.conversations': jsonEncode(<Object?>[conversation.toJson()]),
    });
    final prefs = await SharedPreferences.getInstance();
    QueryExecutor? executor;

    final result = await bootstrapApp(
      loadPreferences: () async => prefs,
      keyStore: MemoryKeyStore(),
      conversationKeyStore: MemoryConversationKeyStore(_key()),
      encryptConversations: true,
      flags: const CoreFlags(useNewStorage: true),
      openDatabase: () => executor = NativeDatabase.memory(),
    );
    addTearDown(() async {
      await executor?.close();
    });

    expect(result.conversationRepository, isNotNull);
    expect(result.conversationStore, isA<RepositoryConversationStore>());
    expect(result.initialChatSnapshot.conversations, hasLength(1));
    expect(result.initialChatSnapshot.conversations.single.title, 'Booted');
    expect(prefs.containsKey('chat.conversations'), isFalse);
  });

  test('boot loads only the active transcript', () async {
    final fixture = await _seededTwoThreadDatabase();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    QueryExecutor? executor;

    final result = await bootstrapApp(
      loadPreferences: () async => prefs,
      keyStore: MemoryKeyStore(),
      conversationKeyStore: MemoryConversationKeyStore(_key()),
      encryptConversations: true,
      flags: const CoreFlags(useNewStorage: true),
      openDatabase: () => executor = NativeDatabase(fixture.file),
    );
    addTearDown(() async {
      await executor?.close();
    });

    expect(result.initialChatSnapshot.activeId, 'c2');
    final byId = <String, Conversation>{
      for (final conversation in result.initialChatSnapshot.conversations)
        conversation.id: conversation,
    };
    expect(byId['c2']!.messages, hasLength(1));
    expect(
      byId['c1']!.messages,
      isEmpty,
      reason: 'a non-active thread must boot as a summary placeholder',
    );
    expect(byId['c1']!.title, 'First');

    final container = ProviderContainer(overrides: result.overrides);
    addTearDown(container.dispose);
    expect(container.read(initialHydratedConversationIdsProvider), <String>{
      'c2',
    });
  });

  test('a missing key with rows in Drift fails boot', () async {
    final fixture = await _seededDatabase();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    QueryExecutor? executor;

    await expectLater(
      bootstrapApp(
        loadPreferences: () async => prefs,
        keyStore: MemoryKeyStore(),
        conversationKeyStore: MemoryConversationKeyStore(),
        encryptConversations: true,
        flags: const CoreFlags(useNewStorage: true),
        openDatabase: () => executor = NativeDatabase(fixture.file),
      ),
      throwsA(isA<ConversationKeyException>()),
    );
    await executor?.close();
  });

  test('a wrong key with rows in Drift fails boot', () async {
    final fixture = await _seededDatabase();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    QueryExecutor? executor;
    final wrongKey = Uint8List.fromList(<int>[
      for (var i = 0; i < 32; i++) 255 - i,
    ]);

    await expectLater(
      bootstrapApp(
        loadPreferences: () async => prefs,
        keyStore: MemoryKeyStore(),
        conversationKeyStore: MemoryConversationKeyStore(wrongKey),
        encryptConversations: true,
        flags: const CoreFlags(useNewStorage: true),
        openDatabase: () => executor = NativeDatabase(fixture.file),
      ),
      throwsA(isA<ConversationKeyException>()),
    );
    await executor?.close();
  });
}

final class _DatabaseFixture {
  const _DatabaseFixture(this.file, this.directory);

  final File file;
  final Directory directory;
}

Future<_DatabaseFixture> _seededTwoThreadDatabase() async {
  final directory = Directory.systemTemp.createTempSync('chatterbox-lazy-');
  addTearDown(() => directory.deleteSync(recursive: true));
  final file = File('${directory.path}/chat.sqlite');
  final database = sql.AppDatabase(NativeDatabase(file));
  final repository = ConversationRepositoryImpl(
    database: database,
    cipher: FieldCipherImpl(_key()),
  );
  await repository.save(
    const Conversation(
      id: 'c1',
      title: 'First',
      messages: <Message>[Message(text: 'old', role: MessageRole.user)],
      updatedAtMs: 100,
    ),
  );
  await repository.save(
    const Conversation(
      id: 'c2',
      title: 'Second',
      messages: <Message>[Message(text: 'new', role: MessageRole.user)],
      updatedAtMs: 200,
    ),
  );
  await repository.saveActiveId('c2');
  await database.close();
  return _DatabaseFixture(file, directory);
}

Future<_DatabaseFixture> _seededDatabase() async {
  final directory = Directory.systemTemp.createTempSync('chatterbox-key-');
  addTearDown(() => directory.deleteSync(recursive: true));
  final file = File('${directory.path}/chat.sqlite');
  final database = sql.AppDatabase(NativeDatabase(file));
  final repository = ConversationRepositoryImpl(
    database: database,
    cipher: FieldCipherImpl(_key()),
  );
  await repository.save(
    const Conversation(
      id: 'c1',
      title: 'Existing',
      messages: <Message>[Message(text: 'hello', role: MessageRole.user)],
      updatedAtMs: 100,
    ),
  );
  await database.close();
  return _DatabaseFixture(file, directory);
}

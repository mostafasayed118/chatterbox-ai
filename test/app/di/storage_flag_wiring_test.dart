import 'dart:typed_data';

import 'package:chat_ai_app/app/bootstrap/bootstrap_result.dart';
import 'package:chat_ai_app/core/data/keys/memory_key_store.dart';
import 'package:chat_ai_app/core/storage/data/crypto/field_cipher_impl.dart';
import 'package:chat_ai_app/core/storage/data/database/app_database.dart'
    as sql;
import 'package:chat_ai_app/features/chat/data/repositories/conversation_repository_impl.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversation_repository_provider.dart';
import 'package:chat_ai_app/features/chat/data/datasources/memory_conversation_store.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/sqlite_test_bootstrap.dart';

void main() {
  setUpAll(configureSqliteForTests);

  test('a boot with the new repository installs its provider', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    final database = sql.AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    final repository = ConversationRepositoryImpl(
      database: database,
      cipher: FieldCipherImpl(
        Uint8List.fromList(<int>[for (var i = 0; i < 32; i++) i]),
      ),
    );

    final result = BootstrapResult(
      preferences: prefs,
      conversationStore: MemoryConversationStore(),
      conversationRepository: repository,
      initialChatSnapshot: const (
        conversations: <Conversation>[],
        activeId: null,
      ),
      keyStore: MemoryKeyStore(),
      initialApiKey: '',
      keyStorageFailed: false,
    );

    final container = ProviderContainer(overrides: result.overrides);
    addTearDown(container.dispose);

    expect(container.read(conversationRepositoryProvider), same(repository));
  });

  test('without the new repository the provider stays unmapped', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();

    final result = BootstrapResult(
      preferences: prefs,
      conversationStore: MemoryConversationStore(),
      initialChatSnapshot: const (
        conversations: <Conversation>[],
        activeId: null,
      ),
      keyStore: MemoryKeyStore(),
      initialApiKey: '',
      keyStorageFailed: false,
    );

    final container = ProviderContainer(overrides: result.overrides);
    addTearDown(container.dispose);

    expect(
      () => container.read(conversationRepositoryProvider),
      throwsA(isA<UnimplementedError>()),
    );
  });
}

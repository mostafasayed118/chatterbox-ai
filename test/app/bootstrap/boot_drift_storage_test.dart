import 'dart:convert';
import 'dart:typed_data';

import 'package:chat_ai_app/app/bootstrap/bootstrap.dart';
import 'package:chat_ai_app/app/di/core_flags.dart';
import 'package:chat_ai_app/app/di/repository_conversation_store.dart';
import 'package:chat_ai_app/core/data/crypto/conversation_cipher.dart';
import 'package:chat_ai_app/core/data/keys/memory_key_store.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:drift/drift.dart' show QueryExecutor;
import 'package:drift/native.dart';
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
}

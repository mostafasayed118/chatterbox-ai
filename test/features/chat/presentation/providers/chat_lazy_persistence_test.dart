import 'dart:typed_data';

import 'package:chat_ai_app/app/di/repository_conversation_store.dart';
import 'package:chat_ai_app/core/storage/data/crypto/field_cipher_impl.dart';
import 'package:chat_ai_app/core/storage/data/database/app_database.dart'
    as sql;
import 'package:chat_ai_app/features/chat/data/repositories/conversation_repository_impl.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/chat_provider.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversation_providers.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversation_repository_provider.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/initial_chat_snapshot.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/chat_container.dart';
import '../../../../helpers/fake_ai_gateway.dart';
import '../../../../support/sqlite_test_bootstrap.dart';

const Conversation _one = Conversation(
  id: 'c1',
  title: 'One',
  updatedAtMs: 100,
  messages: <Message>[
    Message(text: 'one question', role: MessageRole.user),
    Message(text: 'one answer', role: MessageRole.assistant),
  ],
);

const Conversation _two = Conversation(
  id: 'c2',
  title: 'Two',
  updatedAtMs: 200,
  messages: <Message>[
    Message(text: 'two question', role: MessageRole.user),
    Message(text: 'two answer', role: MessageRole.assistant),
  ],
);

const Conversation _twoPlaceholder = Conversation(
  id: 'c2',
  title: 'Two',
  updatedAtMs: 200,
  messages: <Message>[],
);

/// Boots the Drift path with `c2` still a summary placeholder.
Future<(ProviderContainer, ConversationRepositoryImpl)> _lazyContainer() async {
  final db = sql.AppDatabase(NativeDatabase.memory());
  addTearDown(db.close);
  final repository = ConversationRepositoryImpl(
    database: db,
    cipher: FieldCipherImpl(
      Uint8List.fromList(<int>[for (var i = 0; i < 32; i++) i]),
    ),
  );
  await repository.save(_one);
  await repository.save(_two);
  await repository.saveActiveId('c1');

  final snapshot = (
    conversations: <Conversation>[_one, _twoPlaceholder],
    activeId: 'c1',
  );
  final store = RepositoryConversationStore(
    repository,
    initialConversations: snapshot.conversations,
    initialActiveId: 'c1',
  );
  final container = await buildChatContainer(
    gateway: FakeAiGateway(),
    extraOverrides: <Override>[
      conversationStoreProvider.overrideWithValue(store),
      conversationRepositoryProvider.overrideWithValue(repository),
      initialChatSnapshotProvider.overrideWithValue(snapshot),
      initialHydratedConversationIdsProvider.overrideWithValue(<String>{'c1'}),
    ],
  );
  return (container, repository);
}

void main() {
  setUpAll(configureSqliteForTests);

  test('a turn on the active thread does not touch a placeholder', () async {
    final (container, repository) = await _lazyContainer();

    await container.read(chatProvider.notifier).send('new question');
    await pumpEventQueue();

    final stored = await repository.load('c2');
    expect(stored!.title, 'Two');
    expect(stored.messages.map((Message m) => m.text), <String>[
      'two question',
      'two answer',
    ], reason: 'an unloaded thread must never be rewritten from a placeholder');
    final active = await repository.load('c1');
    expect(active!.messages.last.text, FakeAiGateway.defaultReplyContent);
  });

  test('renaming a placeholder hydrates it before writing', () async {
    final (container, repository) = await _lazyContainer();

    await container
        .read(chatProvider.notifier)
        .renameConversation('c2', 'Renamed')
        .done;

    final stored = await repository.load('c2');
    expect(stored!.title, 'Renamed');
    expect(stored.messages.map((Message m) => m.text), <String>[
      'two question',
      'two answer',
    ]);
  });

  test('deleting a placeholder removes the stored thread', () async {
    final (container, repository) = await _lazyContainer();

    await container.read(chatProvider.notifier).deleteConversation('c2').done;

    expect(await repository.load('c2'), isNull);
    expect(
      (await repository.load('c1'))!.messages.map((Message m) => m.text),
      <String>['one question', 'one answer'],
    );
  });

  test('deleting the active thread hydrates the survivor', () async {
    final (container, _) = await _lazyContainer();

    await container.read(chatProvider.notifier).deleteConversation('c1').done;
    await pumpEventQueue();

    final state = container.read(chatProvider);
    expect(state.activeId, 'c2');
    expect(state.messages.map((Message m) => m.text), <String>[
      'two question',
      'two answer',
    ], reason: 'the newest survivor is a summary placeholder and must load');
  });
}

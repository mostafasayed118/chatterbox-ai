import 'dart:typed_data';

import 'package:chat_ai_app/app/di/repository_conversation_store.dart';
import 'package:chat_ai_app/core/storage/data/crypto/field_cipher_impl.dart';
import 'package:chat_ai_app/core/storage/data/database/app_database.dart'
    as sql;
import 'package:chat_ai_app/features/chat/data/repositories/conversation_repository_impl.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/domain/ports/conversation_repository.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/chat_provider.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversation_providers.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversation_repository_provider.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/initial_chat_snapshot.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/chat_container.dart';
import '../../../../support/sqlite_test_bootstrap.dart';

void main() {
  setUpAll(configureSqliteForTests);

  test('loadEarlier prepends the older window once', () async {
    final db = sql.AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repository = ConversationRepositoryImpl(
      database: db,
      cipher: FieldCipherImpl(
        Uint8List.fromList(<int>[for (var i = 0; i < 32; i++) i]),
      ),
    );
    await repository.save(
      Conversation(
        id: 'long',
        title: 'Long',
        updatedAtMs: 130,
        messages: <Message>[
          for (var i = 1; i <= 130; i++)
            Message(text: 'm$i', role: MessageRole.user),
        ],
      ),
    );
    final MessagePage page = await repository.loadMessages('long', limit: 100);
    expect(page.items, hasLength(100));
    expect(page.hasMore, isTrue);

    final container = await buildChatContainer(
      extraOverrides: <Override>[
        conversationRepositoryProvider.overrideWithValue(repository),
        initialChatSnapshotProvider.overrideWithValue((
          conversations: <Conversation>[
            Conversation(
              id: 'long',
              title: 'Long',
              updatedAtMs: 130,
              messages: page.items,
            ),
          ],
          activeId: 'long',
        )),
        initialMessageWindowsProvider.overrideWithValue(<String, MessageWindow>{
          'long': (oldestSeq: page.oldestSeq, hasEarlier: true),
        }),
      ],
    );
    final notifier = container.read(chatProvider.notifier);
    expect(container.read(chatProvider).messages, hasLength(100));
    expect(notifier.hasEarlierMessages, isTrue);

    await notifier.loadEarlier();

    final messages = container.read(chatProvider).messages;
    expect(messages, hasLength(130));
    expect(messages.first.text, 'm1');
    expect(messages.last.text, 'm130');
    expect(notifier.hasEarlierMessages, isFalse);

    await notifier.loadEarlier();
    expect(
      container.read(chatProvider).messages,
      hasLength(130),
      reason: 'a second page request must be a no-op',
    );
  });

  test('renaming a partial window keeps every stored message', () async {
    final db = sql.AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repository = ConversationRepositoryImpl(
      database: db,
      cipher: FieldCipherImpl(
        Uint8List.fromList(<int>[for (var i = 0; i < 32; i++) i]),
      ),
    );
    await repository.save(
      Conversation(
        id: 'long',
        title: 'Long',
        updatedAtMs: 130,
        messages: <Message>[
          for (var i = 1; i <= 130; i++)
            Message(text: 'm$i', role: MessageRole.user),
        ],
      ),
    );
    final MessagePage page = await repository.loadMessages('long', limit: 100);

    final container = await buildChatContainer(
      extraOverrides: <Override>[
        conversationRepositoryProvider.overrideWithValue(repository),
        initialChatSnapshotProvider.overrideWithValue((
          conversations: <Conversation>[
            Conversation(
              id: 'long',
              title: 'Long',
              updatedAtMs: 130,
              messages: page.items,
            ),
          ],
          activeId: 'long',
        )),
        initialMessageWindowsProvider.overrideWithValue(<String, MessageWindow>{
          'long': (oldestSeq: page.oldestSeq, hasEarlier: true),
        }),
      ],
    );

    await container
        .read(chatProvider.notifier)
        .renameConversation('long', 'Renamed')
        .done;

    final stored = await repository.load('long');
    expect(stored!.title, 'Renamed');
    expect(stored.messages, hasLength(130));
  });

  test('an unrelated write never replaces a partial window', () async {
    final db = sql.AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repository = ConversationRepositoryImpl(
      database: db,
      cipher: FieldCipherImpl(
        Uint8List.fromList(<int>[for (var i = 0; i < 32; i++) i]),
      ),
    );
    await repository.save(
      Conversation(
        id: 'long',
        title: 'Long',
        updatedAtMs: 250,
        messages: <Message>[
          for (var i = 1; i <= 250; i++)
            Message(text: 'm$i', role: MessageRole.user),
        ],
      ),
    );
    final MessagePage page = await repository.loadMessages('long', limit: 100);
    const placeholder = Conversation(
      id: 'long',
      title: 'Long',
      updatedAtMs: 250,
      messages: <Message>[],
    );
    final store = RepositoryConversationStore(
      repository,
      initialConversations: <Conversation>[placeholder],
      initialActiveId: 'long',
    );

    final container = await buildChatContainer(
      extraOverrides: <Override>[
        conversationStoreProvider.overrideWithValue(store),
        conversationRepositoryProvider.overrideWithValue(repository),
        initialChatSnapshotProvider.overrideWithValue((
          conversations: <Conversation>[
            Conversation(
              id: 'long',
              title: 'Long',
              updatedAtMs: 250,
              messages: page.items,
            ),
          ],
          activeId: 'long',
        )),
        initialMessageWindowsProvider.overrideWithValue(<String, MessageWindow>{
          'long': (oldestSeq: page.oldestSeq, hasEarlier: true),
        }),
      ],
    );
    final notifier = container.read(chatProvider.notifier);

    notifier.newConversation();
    final freshId = container.read(chatProvider).activeId!;
    await notifier.renameConversation(freshId, 'Fresh').done;

    final stored = await repository.load('long');
    expect(
      stored!.messages,
      hasLength(250),
      reason: 'a partial window must never be written as the whole thread',
    );
  });
}

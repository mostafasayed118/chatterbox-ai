import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversation_repository_provider.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversations_page_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/chat_container.dart';
import '../../../../helpers/fake_conversation_repository.dart';

void main() {
  test('loads the first page and appends the next one', () async {
    final repository = FakeConversationRepository(45);
    final container = ProviderContainer(
      overrides: <Override>[
        conversationRepositoryProvider.overrideWithValue(repository),
      ],
    );
    addTearDown(container.dispose);

    final first = await container.read(conversationsPageProvider.future);
    expect(first.items, hasLength(30));
    expect(first.hasMore, isTrue);
    expect(first.total, 45);

    await container.read(conversationsPageProvider.notifier).loadMore();

    final after = container.read(conversationsPageProvider).requireValue;
    expect(after.items, hasLength(45));
    expect(after.items.last.id, 'c44');
    expect(after.hasMore, isFalse);
    expect(repository.pageCalls, 2);
  });

  test(
    'falls back to the chat state when no repository is installed',
    () async {
      final container = await buildChatContainer();

      final page = await container.read(conversationsPageProvider.future);

      expect(page.items, hasLength(1));
      expect(page.hasMore, isFalse);
      expect(page.total, 1);
    },
  );

  test(
    'body-only hits stay newest-first without an in-memory summary',
    () async {
      final repository = FakeConversationRepository(0);
      repository.stored['old'] = const Conversation(
        id: 'old',
        title: 'Old',
        updatedAtMs: 1,
        messages: <Message>[
          Message(text: 'needle old', role: MessageRole.user),
        ],
      );
      repository.stored['new'] = const Conversation(
        id: 'new',
        title: 'New',
        updatedAtMs: 9,
        messages: <Message>[
          Message(text: 'needle new', role: MessageRole.user),
        ],
      );
      final container = await buildChatContainer(
        extraOverrides: <Override>[
          conversationRepositoryProvider.overrideWithValue(repository),
        ],
      );

      final results = await container.read(
        conversationSearchResultsProvider('needle').future,
      );

      expect(results.map((Conversation c) => c.id), <String>['new', 'old']);
    },
  );
}

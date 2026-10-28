import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/features/chat/domain/ports/conversation_store.dart';
import 'package:chat_ai_app/features/chat/data/datasources/memory_conversation_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Conversation thread(String id, {int updatedAtMs = 1, String? text}) {
  return Conversation(
    id: id,
    messages:
        text == null
            ? const <Message>[]
            : <Message>[Message(text: text, role: MessageRole.user)],
    updatedAtMs: updatedAtMs,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('works without any SharedPreferences plugin', () async {
    // No SharedPreferences.setMockInitialValues call in this file before this
    // test: any store access would throw MissingPluginException.
    final store = MemoryConversationStore();

    expect(await store.saveAll(<Conversation>[thread('a')]), isTrue);
    expect(store.loadAll().map((conversation) => conversation.id), <String>[
      'a',
    ]);
    expect(await store.saveActiveId('a'), isTrue);
    expect(store.loadActiveId(), 'a');
    expect(await store.migrateToEncrypted(), isTrue);
    expect(await store.clear(), isTrue);
    expect(store.loadAll(), isEmpty);
  });

  test('round-trips conversations newest first', () async {
    final store = MemoryConversationStore();

    await store.saveAll(<Conversation>[
      thread('old', updatedAtMs: 1, text: 'first'),
      thread('new', updatedAtMs: 3, text: 'third'),
      thread('mid', updatedAtMs: 2, text: 'second'),
    ]);

    final loaded = store.loadAll();
    expect(loaded.map((conversation) => conversation.id), <String>[
      'new',
      'mid',
      'old',
    ]);
    expect(loaded.first.messages.single.text, 'third');
  });

  test('loads the initial conversations newest first', () {
    final store = MemoryConversationStore(<Conversation>[
      thread('old', updatedAtMs: 1),
      thread('new', updatedAtMs: 2),
    ]);

    expect(store.loadAll().map((conversation) => conversation.id), <String>[
      'new',
      'old',
    ]);
  });

  test('tracks and clears the active id', () async {
    final store = MemoryConversationStore();

    expect(store.loadActiveId(), isNull);
    await store.saveActiveId('a');
    expect(store.loadActiveId(), 'a');
    await store.saveActiveId(null);
    expect(store.loadActiveId(), isNull);

    await store.saveActiveId('b');
    await store.clear();
    expect(store.loadActiveId(), isNull);
    expect(store.loadAll(), isEmpty);
  });

  test('never reads or writes chat preferences', () async {
    final values = <String, Object>{
      ConversationStore.conversationIdsKey: '["a"]',
      ConversationStore.activeIdKey: 'a',
      ConversationStore.conversationsKey: Conversation.encodeAll(<Conversation>[
        thread('a', text: 'disk'),
      ]),
      ConversationStore.conversationKey('a'):
          thread('a', text: 'disk').encode(),
      ConversationStore.deletedConversationIdsKey: '["gone"]',
    };
    SharedPreferences.setMockInitialValues(values);
    final preferences = await SharedPreferences.getInstance();
    final keysBefore = preferences.getKeys();

    final store = MemoryConversationStore();
    await store.saveAll(<Conversation>[thread('memory', text: 'RAM')]);
    await store.saveActiveId('memory');
    await store.migrateToEncrypted();
    await store.clear();

    expect(preferences.getKeys(), keysBefore);
    expect(
      preferences.getString(ConversationStore.conversationIdsKey),
      '["a"]',
    );
    expect(preferences.getString(ConversationStore.activeIdKey), 'a');
    expect(
      preferences.getString(ConversationStore.conversationKey('memory')),
      isNull,
    );
  });
}

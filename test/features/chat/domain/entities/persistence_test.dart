import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/features/chat/domain/ports/conversation_store.dart';
import 'package:chat_ai_app/features/chat/data/datasources/prefs_conversation_store.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/chat_provider.dart';
import 'package:chat_ai_app/features/chat/presentation/screens/conversations_screen.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../helpers/chat_container.dart';
import '../../../../helpers/fake_ai_gateway.dart';
import '../../../../helpers/l10n.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Message user(String text) => Message(text: text, role: MessageRole.user);
  Message ai(String text) => Message(text: text, role: MessageRole.assistant);

  Iterable<String> perThreadKeys(SharedPreferences prefs) => prefs
      .getKeys()
      .where((key) => key.startsWith(ConversationStore.conversationKeyPrefix));

  group('Conversation', () {
    test('round-trips through JSON', () {
      final conversation = Conversation(
        id: 'abc',
        title: 'Hello',
        updatedAtMs: 1700000000000,
        messages: <Message>[
          user('Hello'),
          const Message(
            text: 'boom',
            role: MessageRole.assistant,
            status: MessageStatus.error,
            reasoning: 'why',
            error: 'boom',
          ),
        ],
      );

      final restored = Conversation.fromJson(conversation.toJson());

      expect(restored, isNotNull);
      expect(restored!.id, 'abc');
      expect(restored.title, 'Hello');
      expect(restored.updatedAtMs, 1700000000000);
      expect(restored.messages, hasLength(2));
      expect(restored.messages.first.role, MessageRole.user);
      expect(restored.messages.last.status, MessageStatus.error);
      expect(restored.messages.last.reasoning, 'why');
      expect(restored.messages.last.error, 'boom');
    });

    test('drops unusable records instead of losing everything', () {
      final decoded = Conversation.decodeAll(
        '[{"id":"ok","messages":[]},'
        '{"messages":[]},'
        '{"id":"","messages":[]},'
        '"nonsense",'
        '{"id":"ok2","messages":[{"text":1,"role":"user"}]}]',
      );

      expect(decoded.map((c) => c.id), <String>['ok', 'ok2']);
      // The malformed message is skipped, the conversation survives.
      expect(decoded.last.messages, isEmpty);
    });

    test('returns an empty list for corrupt JSON', () {
      expect(Conversation.decodeAll('not-json'), isEmpty);
      expect(Conversation.decodeAll('{"a":1}'), isEmpty);
      expect(Conversation.decodeAll(''), isEmpty);
    });

    test('derives a title from the first user turn, truncated', () {
      expect(Conversation.titleFrom(<Message>[]), isNull);
      expect(
        Conversation.titleFrom(<Message>[ai('hi'), user('  spaced   out  ')]),
        'spaced out',
      );
      final long = Conversation.titleFrom(<Message>[user('a' * 100)]);
      expect(long!.length, 48);
      expect(long.endsWith('…'), isTrue);
    });

    test('never splits a surrogate pair when truncating a title', () {
      // 46 ASCII units put the emoji's surrogate pair across the cut at 47.
      final title = Conversation.titleFrom(<Message>[
        user('${'a' * 46}😀 still going'),
      ]);

      expect(title, '${'a' * 46}…');
      for (final unit in title!.codeUnits) {
        expect(
          unit >= 0xD800 && unit <= 0xDBFF,
          isFalse,
          reason: 'a lone high surrogate is not valid text',
        );
      }
    });
  });

  group('ConversationStore', () {
    late SharedPreferences prefs;
    late ConversationStore store;

    setUp(() async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      prefs = await SharedPreferences.getInstance();
      store = PrefsConversationStore(prefs);
    });

    test('saves and loads newest-first', () async {
      await store.saveAll(<Conversation>[
        const Conversation(id: 'old', messages: <Message>[], updatedAtMs: 1),
        const Conversation(id: 'new', messages: <Message>[], updatedAtMs: 2),
      ]);

      expect(store.loadAll().map((c) => c.id), <String>['new', 'old']);
    });

    test('persists and clears the active id', () async {
      expect(store.loadActiveId(), isNull);
      await store.saveActiveId('abc');
      expect(store.loadActiveId(), 'abc');
      await store.saveActiveId(null);
      expect(store.loadActiveId(), isNull);
    });

    test('skips the platform write when the active id is unchanged', () async {
      await store.saveActiveId('abc');
      // Simulate a value the store did not write (another writer touched the
      // key). An unchanged save must not overwrite it.
      await prefs.setString(ConversationStore.activeIdKey, 'external');

      await store.saveActiveId('abc');

      expect(prefs.getString(ConversationStore.activeIdKey), 'external');
    });

    test('clear removes every stored key', () async {
      await store.saveAll(<Conversation>[
        const Conversation(id: 'a', messages: <Message>[], updatedAtMs: 1),
      ]);
      await store.saveActiveId('a');

      await store.clear();

      expect(store.loadAll(), isEmpty);
      expect(store.loadActiveId(), isNull);
      expect(
        prefs.getKeys().where(
          (k) => k.startsWith(ConversationStore.conversationKeyPrefix),
        ),
        isEmpty,
      );
    });
  });

  group('ChatNotifier persistence', () {
    late SharedPreferences prefs;
    late FakeAiGateway gateway;

    Future<ProviderContainer> container() async {
      prefs = await mockPreferences();
      gateway = FakeAiGateway();
      return buildChatContainer(gateway: gateway, prefs: prefs);
    }

    test('starts with one empty conversation', () async {
      final c = await container();
      final state = c.read(chatProvider);
      expect(state.conversations, hasLength(1));
      expect(state.messages, isEmpty);
      expect(state.activeId, state.conversations.first.id);
    });

    test('keeps every thread from a legacy store and deletes none', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final seeded = await SharedPreferences.getInstance();
      await seeded.setString(
        ConversationStore.conversationsKey,
        Conversation.encodeAll(<Conversation>[
          for (var i = 0; i < 150; i++)
            Conversation(
              id: 'c$i',
              messages: const <Message>[],
              updatedAtMs: i + 1,
            ),
        ]),
      );
      final c = await buildChatContainer(
        gateway: FakeAiGateway(),
        prefs: seeded,
      );

      final state = c.read(chatProvider);
      expect(state.conversations, hasLength(150));
      expect(state.conversations.first.id, 'c149');

      await pumpEventQueue();
      await c.read(chatProvider.notifier).send('still here');
      await pumpEventQueue();

      expect(PrefsConversationStore(seeded).loadAll(), hasLength(150));
      expect(
        perThreadKeys(seeded),
        hasLength(150),
        reason: 'the creation limit must never delete an existing thread',
      );
    });

    test('creating a thread at 150 is allowed and deletes nothing', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final seeded = await SharedPreferences.getInstance();
      await PrefsConversationStore(seeded).saveAll(<Conversation>[
        for (var i = 0; i < 150; i++)
          Conversation(
            id: 'c$i',
            messages: const <Message>[],
            updatedAtMs: i + 1,
          ),
      ]);
      final c = await buildChatContainer(
        gateway: FakeAiGateway(),
        prefs: seeded,
      );
      final notifier = c.read(chatProvider.notifier);
      final before = <String>{
        for (final conversation in c.read(chatProvider).conversations)
          conversation.id,
      };
      expect(before, hasLength(150));

      final bool created = notifier.newConversation();

      expect(created, isTrue);
      final state = c.read(chatProvider);
      expect(state.conversations, hasLength(151));
      expect(state.messages, isEmpty);
      expect(state.activeId, isNotNull);
      expect(
        state.activeId,
        isNot(isIn(before)),
        reason: 'the new thread must be a new id, not a reused one',
      );
      expect(
        state.conversations.first.id,
        state.activeId,
        reason: 'the new thread is active and newest-first',
      );
      expect(
        <String>{
          for (final conversation in state.conversations) conversation.id,
        }.containsAll(before),
        isTrue,
        reason: 'a new thread must never evict an existing one',
      );

      await pumpEventQueue();
      expect(perThreadKeys(seeded), hasLength(151));
      final reloaded = PrefsConversationStore(seeded).loadAll();
      expect(reloaded, hasLength(151));
      expect(
        <String>{
          for (final conversation in reloaded) conversation.id,
        }.containsAll(before),
        isTrue,
      );
    });

    test('creating a thread below the limit succeeds', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final seeded = await SharedPreferences.getInstance();
      await PrefsConversationStore(seeded).saveAll(<Conversation>[
        for (var i = 0; i < 99; i++)
          Conversation(
            id: 'c$i',
            messages: const <Message>[],
            updatedAtMs: i + 1,
          ),
      ]);
      final c = await buildChatContainer(
        gateway: FakeAiGateway(),
        prefs: seeded,
      );

      final bool created = c.read(chatProvider.notifier).newConversation();

      expect(created, isTrue);
      expect(c.read(chatProvider).conversations, hasLength(100));
      await pumpEventQueue();
      expect(perThreadKeys(seeded), hasLength(100));
    });

    test('persists messages and the derived title', () async {
      final c = await container();
      await c.read(chatProvider.notifier).send('hello there');

      final state = c.read(chatProvider);
      expect(state.messages, hasLength(2));
      expect(state.active!.title, 'hello there');

      final reloaded = PrefsConversationStore(prefs).loadAll();
      expect(reloaded, hasLength(1));
      expect(reloaded.first.messages, hasLength(2));
      expect(reloaded.first.title, 'hello there');
      expect(PrefsConversationStore(prefs).loadActiveId(), state.activeId);
    });

    test('restores the saved conversation on a new container', () async {
      final first = await container();
      await first.read(chatProvider.notifier).send('remember me');
      final activeId = first.read(chatProvider).activeId;

      final second = await buildChatContainer(
        gateway: FakeAiGateway(),
        prefs: prefs,
      );

      final state = second.read(chatProvider);
      expect(state.activeId, activeId);
      expect(state.messages, hasLength(2));
      expect(state.messages.first.text, 'remember me');
    });

    test('newConversation adds and activates an empty thread', () async {
      final c = await container();
      await c.read(chatProvider.notifier).send('first');
      final before = <String>{
        for (final conversation in c.read(chatProvider).conversations)
          conversation.id,
      };

      c.read(chatProvider.notifier).newConversation();
      final state = c.read(chatProvider);
      expect(state.conversations, hasLength(before.length + 1));
      expect(state.messages, isEmpty);
      expect(state.activeId, isNotNull);
      expect(state.activeId, isNot(isIn(before)));
      expect(state.conversations.first.id, state.activeId);
    });

    test('open switches threads; delete falls back to the newest', () async {
      final c = await container();
      final notifier = c.read(chatProvider.notifier);
      await notifier.send('first');
      final firstId = c.read(chatProvider).activeId!;
      notifier.newConversation();
      final secondId = c.read(chatProvider).activeId!;
      await notifier.send('second');

      await notifier.open(firstId);
      expect(c.read(chatProvider).activeId, firstId);
      expect(c.read(chatProvider).messages.first.text, 'first');

      notifier.deleteConversation(firstId);
      expect(c.read(chatProvider).activeId, secondId);
      expect(c.read(chatProvider).conversations, hasLength(1));
    });

    test('deleting the last thread starts a fresh one', () async {
      final c = await container();
      final id = c.read(chatProvider).activeId!;

      c.read(chatProvider.notifier).deleteConversation(id);

      final state = c.read(chatProvider);
      expect(state.conversations, hasLength(1));
      expect(state.activeId, isNot(id));
      expect(state.messages, isEmpty);
    });

    test('deleteAllConversations resets to one empty thread', () async {
      final c = await container();
      await c.read(chatProvider.notifier).send('one');
      c.read(chatProvider.notifier).newConversation();
      // A legacy whole-history blob must not survive the delete-all.
      await prefs.setString(
        ConversationStore.conversationsKey,
        Conversation.encodeAll(<Conversation>[
          const Conversation(
            id: 'legacy',
            messages: <Message>[],
            updatedAtMs: 1,
          ),
        ]),
      );

      await c.read(chatProvider.notifier).deleteAllConversations();
      await pumpEventQueue();

      expect(c.read(chatProvider).conversations, hasLength(1));
      expect(c.read(chatProvider).messages, isEmpty);
      expect(
        prefs.getString(ConversationStore.conversationsKey),
        isNull,
        reason: 'delete-all must remove the legacy blob, not only the index',
      );
      final saved = PrefsConversationStore(prefs).loadAll();
      expect(saved, hasLength(1));
      expect(saved.single.messages, isEmpty);
      expect(PrefsConversationStore(prefs).loadActiveId(), saved.single.id);
    });
  });

  group('ConversationsScreen', () {
    testWidgets('lists titles and opens a thread', (tester) async {
      final FakeAiGateway gateway = FakeAiGateway();
      final container = await buildChatContainer(gateway: gateway);

      final notifier = container.read(chatProvider.notifier);
      await notifier.send('alpha chat');
      notifier.newConversation();
      await notifier.send('beta chat');
      final betaId = container.read(chatProvider).activeId!;

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: ConversationsScreen(),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('alpha chat'), findsOneWidget);
      expect(find.text('beta chat'), findsOneWidget);

      await tester.tap(find.text('alpha chat'));
      await tester.pumpAndSettle();
      // Let the model-list future settle: the first request now reads the
      // effective model, which subscribes to aiModelsProvider.
      await tester.pumpAndSettle();

      expect(container.read(chatProvider).activeId, isNot(betaId));
      expect(container.read(chatProvider).messages.first.text, 'alpha chat');
    });

    testWidgets('delete-all leaves the fresh thread listed', (tester) async {
      final container = await buildChatContainer();
      await container.read(chatProvider.notifier).deleteAllConversations();

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: ConversationsScreen(),
          ),
        ),
      );
      await tester.pump();

      // deleteAll always leaves one fresh thread, so the list is never empty;
      // assert the real surface instead of an OR that always passes.
      expect(find.text(enL10n.noConversations), findsNothing);
      expect(find.byType(ListTile), findsOneWidget);
      expect(
        container.read(chatProvider).conversations,
        hasLength(1),
        reason: 'the fresh thread is the only saved thread',
      );
    });
  });
}

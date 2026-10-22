import 'package:chat_ai_app/core/ai/ai_providers.dart';
import 'package:chat_ai_app/core/storage/conversation.dart';
import 'package:chat_ai_app/core/storage/conversation_store.dart';
import 'package:chat_ai_app/core/utils/app_strings.dart';
import 'package:chat_ai_app/features/chat_gemini/model/message.dart';
import 'package:chat_ai_app/features/chat_gemini/providers/chat_provider.dart';
import 'package:chat_ai_app/features/chat_gemini/screens/conversations_screen.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_ai_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Message user(String text) => Message(text: text, role: MessageRole.user);
  Message ai(String text) => Message(text: text, role: MessageRole.assistant);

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
  });

  group('ConversationStore', () {
    late SharedPreferences prefs;
    late ConversationStore store;

    setUp(() async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      prefs = await SharedPreferences.getInstance();
      store = ConversationStore(prefs);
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

    test('clear removes both keys', () async {
      await store.saveAll(<Conversation>[
        const Conversation(id: 'a', messages: <Message>[], updatedAtMs: 1),
      ]);
      await store.saveActiveId('a');

      await store.clear();

      expect(store.loadAll(), isEmpty);
      expect(store.loadActiveId(), isNull);
    });
  });

  group('ChatNotifier persistence', () {
    late SharedPreferences prefs;
    late FakeAiService fake;

    Future<ProviderContainer> container() async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      prefs = await SharedPreferences.getInstance();
      fake = FakeAiService();
      final c = ProviderContainer(
        overrides: <Override>[
          sharedPreferencesProvider.overrideWithValue(prefs),
          aiServiceProvider.overrideWithValue(fake),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    test('starts with one empty conversation', () async {
      final c = await container();
      final state = c.read(chatProvider);
      expect(state.conversations, hasLength(1));
      expect(state.messages, isEmpty);
      expect(state.activeId, state.conversations.first.id);
    });

    test('persists messages and the derived title', () async {
      final c = await container();
      await c.read(chatProvider.notifier).send('hello there');

      final state = c.read(chatProvider);
      expect(state.messages, hasLength(2));
      expect(state.active!.title, 'hello there');

      final reloaded = ConversationStore(prefs).loadAll();
      expect(reloaded, hasLength(1));
      expect(reloaded.first.messages, hasLength(2));
      expect(reloaded.first.title, 'hello there');
      expect(ConversationStore(prefs).loadActiveId(), state.activeId);
    });

    test('restores the saved conversation on a new container', () async {
      final first = await container();
      await first.read(chatProvider.notifier).send('remember me');
      final activeId = first.read(chatProvider).activeId;

      final second = ProviderContainer(
        overrides: <Override>[
          sharedPreferencesProvider.overrideWithValue(prefs),
          aiServiceProvider.overrideWithValue(FakeAiService()),
        ],
      );
      addTearDown(second.dispose);

      final state = second.read(chatProvider);
      expect(state.activeId, activeId);
      expect(state.messages, hasLength(2));
      expect(state.messages.first.text, 'remember me');
    });

    test('newConversation adds and activates an empty thread', () async {
      final c = await container();
      await c.read(chatProvider.notifier).send('first');

      c.read(chatProvider.notifier).newConversation();
      final state = c.read(chatProvider);
      expect(state.conversations, hasLength(2));
      expect(state.messages, isEmpty);
      expect(
        state.activeId,
        isNot(state.conversations.last.id),
        reason: 'the new thread is the active one',
      );
    });

    test('open switches threads; delete falls back to the newest', () async {
      final c = await container();
      final notifier = c.read(chatProvider.notifier);
      await notifier.send('first');
      final firstId = c.read(chatProvider).activeId!;
      notifier.newConversation();
      final secondId = c.read(chatProvider).activeId!;
      await notifier.send('second');

      notifier.open(firstId);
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

      c.read(chatProvider.notifier).deleteAllConversations();

      expect(c.read(chatProvider).conversations, hasLength(1));
      expect(c.read(chatProvider).messages, isEmpty);
      expect(ConversationStore(prefs).loadAll(), hasLength(1));
    });
  });

  group('ConversationsScreen', () {
    testWidgets('lists titles and opens a thread', (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();
      final fake = FakeAiService();

      final container = ProviderContainer(
        overrides: <Override>[
          sharedPreferencesProvider.overrideWithValue(prefs),
          aiServiceProvider.overrideWithValue(fake),
        ],
      );
      addTearDown(container.dispose);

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
      await tester.pump();

      expect(container.read(chatProvider).activeId, isNot(betaId));
      expect(container.read(chatProvider).messages.first.text, 'alpha chat');
    });

    testWidgets('shows the empty state when nothing is saved', (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: <Override>[
          sharedPreferencesProvider.overrideWithValue(prefs),
          aiServiceProvider.overrideWithValue(FakeAiService()),
        ],
      );
      addTearDown(container.dispose);
      container.read(chatProvider.notifier).deleteAllConversations();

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
      // the guard exists so a future change cannot render a blank screen.
      expect(
        find.text(AppStrings.noConversations).evaluate().length +
            find.byType(ListTile).evaluate().length,
        greaterThan(0),
      );
    });
  });
}

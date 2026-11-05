import 'dart:async';

import 'package:chat_ai_app/core/ai/domain/ai_model.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/ai_providers.dart';
import 'package:chat_ai_app/core/ai/domain/ai_service.dart';
import 'package:chat_ai_app/core/ai/domain/ai_types.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/effective_model_provider.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/domain/ports/conversation_store.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversation_providers.dart';
import 'package:chat_ai_app/core/presentation/theme/app_theme.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/chat_provider.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/streaming_answer.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/message_bubble.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/message_list.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../helpers/chat_container.dart';
import '../../../../helpers/counting_conversation_store.dart';
import '../../../../helpers/fake_ai_gateway.dart';
import '../../../../helpers/fake_ai_service.dart';

Future<(ProviderContainer, CountingConversationStore, SharedPreferences)>
_containerWith(FakeAiGateway gateway) async {
  final SharedPreferences prefs = await mockPreferences();
  final CountingConversationStore store = CountingConversationStore(prefs);
  final ProviderContainer container = await buildChatContainer(
    gateway: gateway,
    prefs: prefs,
    extraOverrides: <Override>[
      conversationStoreProvider.overrideWithValue(store),
    ],
  );
  return (container, store, prefs);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('cancelling an in-flight stream', () {
    test(
      'clear ends the old request; a new bubble survives its cleanup',
      () async {
        final StreamController<AiEvent> old = StreamController<AiEvent>();
        addTearDown(old.close);
        final StreamController<AiEvent> fresh = StreamController<AiEvent>();
        addTearDown(fresh.close);
        final FakeAiGateway gateway = FakeAiGateway(streamController: old);
        final (
          ProviderContainer container,
          CountingConversationStore store,
          _,
        ) = await _containerWith(gateway);
        final ChatNotifier notifier = container.read(chatProvider.notifier);

        final Future<void> first = notifier.send('first');
        await pumpEventQueue();
        old.add(const AiDelta(content: 'old'));
        await pumpEventQueue();
        expect(container.read(streamingAnswerProvider)?.text, 'old');

        notifier.clear();
        // Start the next request before the old one's cleanup microtask runs.
        gateway.streamController = fresh;
        final Future<void> second = notifier.send('second');
        await first;
        fresh.add(const AiDelta(content: 'new'));
        await pumpEventQueue();

        expect(
          container.read(streamingAnswerProvider)?.text,
          'new',
          reason: 'the old stream must not clear the new bubble',
        );
        expect(old.hasListener, isFalse, reason: 'clear cancels the request');

        fresh.add(const AiFinished(finishReason: 'stop'));
        await second;
        await pumpEventQueue();

        expect(
          container.read(chatProvider).messages.map((Message m) => m.text),
          <String>['second', 'new'],
        );
        expect(store.loadAll().single.messages.last.text, 'new');
      },
    );

    test(
      'delete-all cancels the request and removes the legacy blob',
      () async {
        final StreamController<AiEvent> source = StreamController<AiEvent>();
        addTearDown(source.close);
        final (
          ProviderContainer container,
          CountingConversationStore store,
          SharedPreferences prefs,
        ) = await _containerWith(FakeAiGateway(streamController: source));
        final ChatNotifier notifier = container.read(chatProvider.notifier);

        final Future<void> pending = notifier.send('hi');
        await pumpEventQueue();
        source.add(const AiDelta(content: 'half'));
        await pumpEventQueue();
        expect(container.read(streamingAnswerProvider), isNotNull);
        await prefs.setString(ConversationStore.conversationsKey, '[]');

        await notifier.deleteAllConversations();
        await pending;
        await pumpEventQueue();

        expect(
          source.hasListener,
          isFalse,
          reason: 'delete-all cancels the request',
        );
        expect(container.read(streamingAnswerProvider), isNull);
        expect(container.read(chatProvider).isSending, isFalse);
        expect(container.read(chatProvider).conversations, hasLength(1));
        expect(container.read(chatProvider).messages, isEmpty);
        expect(prefs.getString(ConversationStore.conversationsKey), isNull);
        final saved = store.loadAll();
        expect(saved, hasLength(1));
        expect(saved.single.messages, isEmpty);
      },
    );
  });

  group('streaming epoch', () {
    test('an older request cannot update or clear a newer bubble', () {
      final ProviderContainer container = ProviderContainer();
      addTearDown(container.dispose);
      final StreamingAnswerNotifier streaming = container.read(
        streamingAnswerProvider.notifier,
      );

      streaming.start('thread', 1);
      streaming.start('thread', 2);
      streaming.update(1, text: 'stale');
      expect(container.read(streamingAnswerProvider)?.text, '');

      streaming.clear(conversationId: 'thread', requestId: 1);
      expect(container.read(streamingAnswerProvider)?.requestId, 2);

      streaming.update(2, text: 'fresh');
      expect(container.read(streamingAnswerProvider)?.text, 'fresh');

      streaming.clear(conversationId: 'thread', requestId: 2);
      expect(container.read(streamingAnswerProvider), isNull);
    });
  });

  group('opening a thread', () {
    test('writes only the active id, not the transcripts', () async {
      final (
        ProviderContainer container,
        CountingConversationStore store,
        _,
      ) = await _containerWith(FakeAiGateway());
      final ChatNotifier notifier = container.read(chatProvider.notifier);

      await notifier.send('first');
      notifier.newConversation();
      await notifier.send('second');
      await pumpEventQueue();

      final String firstId = container.read(chatProvider).conversations.last.id;
      final int savesBefore = store.saves;

      notifier.open(firstId);
      await pumpEventQueue();

      expect(store.saves, savesBefore, reason: 'open must not saveAll');
      expect(store.loadActiveId(), firstId);
      expect(container.read(chatProvider).activeId, firstId);
    });
  });

  group('effective model', () {
    test(
      'a selected id the provider does not serve falls back for send',
      () async {
        final SharedPreferences prefs = await mockPreferences();
        await prefs.setString(
          SelectedModelNotifier.storageKey,
          'retired-model',
        );
        final FakeAiService fake = FakeAiService(
          models: const <AiModel>[AiModel(id: 'served', displayName: 'Served')],
        );
        final FakeAiGateway gateway = FakeAiGateway();
        final ProviderContainer container = await buildChatContainer(
          fake: fake,
          gateway: gateway,
          prefs: prefs,
        );

        await container.read(aiModelsProvider.future);
        expect(container.read(effectiveModelProvider), 'served');

        await container.read(chatProvider.notifier).send('hi');
        expect(gateway.requests.last.modelId, 'served');
      },
    );

    test(
      'the default model wins when it is served, else the first model',
      () async {
        final SharedPreferences prefs = await mockPreferences();
        await prefs.setString(
          SelectedModelNotifier.storageKey,
          'retired-model',
        );
        final ProviderContainer container = await buildChatContainer(
          fake: FakeAiService(
            models: const <AiModel>[
              AiModel(id: 'other', displayName: 'Other'),
              AiModel(id: AiModel.defaultId, displayName: 'Default'),
            ],
          ),
          prefs: prefs,
        );

        await container.read(aiModelsProvider.future);
        expect(container.read(effectiveModelProvider), AiModel.defaultId);
      },
    );
  });

  group('message list element reuse', () {
    testWidgets('an append keeps the visible bubbles mounted', (tester) async {
      final ProviderContainer container = await buildChatContainer(
        gateway: FakeAiGateway(),
      );
      final ChatNotifier notifier = container.read(chatProvider.notifier);
      await notifier.send('first question');

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: lightModeTheme,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: MessageList(onPromptSelected: (_) {})),
          ),
        ),
      );
      await tester.pump();

      final Finder firstBubble = find.text('first question');
      expect(firstBubble, findsOneWidget);
      final Element before = tester.element(firstBubble);

      await notifier.send('second question');
      await tester.pump();

      expect(find.text('second question'), findsOneWidget);
      expect(
        tester.element(firstBubble),
        same(before),
        reason: 'the existing bubble element must survive the append',
      );

      // Settle the model-list future the first request subscribed to.
      await tester.pumpAndSettle();
    });

    testWidgets('identical turns keep one element each across an append', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1000, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final FakeAiGateway gateway = FakeAiGateway(
        reply: const AiReply(content: 'same answer'),
      );
      final ProviderContainer container = await buildChatContainer(
        gateway: gateway,
      );
      final ChatNotifier notifier = container.read(chatProvider.notifier);
      await notifier.send('same question');
      await notifier.send('same question');

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: lightModeTheme,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: MessageList(onPromptSelected: (_) {})),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('same question'), findsNWidgets(2));
      expect(find.text('same answer'), findsNWidgets(2));
      expect(find.byType(MessageBubble), findsNWidgets(4));

      await notifier.send('third question');
      await tester.pump();

      expect(
        find.text('same question'),
        findsNWidgets(2),
        reason: 'identity keys must not collapse duplicate turns',
      );
      expect(find.text('same answer'), findsNWidgets(3));
      expect(
        find.byType(MessageBubble),
        findsNWidgets(6),
        reason: 'no element may be dropped when equal messages coexist',
      );
      await tester.pumpAndSettle();
    });
  });
}

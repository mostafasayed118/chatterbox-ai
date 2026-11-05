import 'dart:async';

import 'package:chat_ai_app/core/ai/domain/ai_service.dart';
import 'package:chat_ai_app/core/ai/domain/ai_types.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversation_providers.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/chat_provider.dart';
import 'package:chat_ai_app/features/chat/domain/entities/chat_state.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/streaming_answer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../helpers/chat_container.dart';
import '../../../../helpers/counting_conversation_store.dart';
import '../../../../helpers/fake_ai_gateway.dart';
import '../../../../helpers/fake_ai_service.dart';
import '../../../../helpers/home_harness.dart';
import '../../../../helpers/l10n.dart';

Future<(ProviderContainer, CountingConversationStore)> _containerWith(
  FakeAiGateway gateway,
) async {
  final SharedPreferences prefs = await mockPreferences();
  final CountingConversationStore store = CountingConversationStore(prefs);
  final ProviderContainer container = await buildChatContainer(
    gateway: gateway,
    prefs: prefs,
    extraOverrides: <Override>[
      conversationStoreProvider.overrideWithValue(store),
    ],
  );
  return (container, store);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ChatNotifier.stop', () {
    test('keeps the partial answer, goes idle and persists once', () async {
      final StreamController<AiEvent> source = StreamController<AiEvent>();
      addTearDown(source.close);
      final FakeAiGateway gateway = FakeAiGateway(streamController: source);
      final (
        ProviderContainer container,
        CountingConversationStore store,
      ) = await _containerWith(gateway);
      final ChatNotifier notifier = container.read(chatProvider.notifier);

      final Future<void> sending = notifier.send('hi');
      await pumpEventQueue();
      expect(container.read(chatProvider).isSending, isTrue);

      source.add(const AiDelta(content: 'partial answer'));
      await pumpEventQueue();
      final StreamingAnswer? streaming = container.read(
        streamingAnswerProvider,
      );
      expect(streaming?.conversationId, container.read(chatProvider).activeId);
      expect(streaming?.text, 'partial answer');
      expect(
        container.read(chatProvider).messages,
        hasLength(1),
        reason: 'the partial answer stays out of the transcript until it ends',
      );

      final int savesBeforeStop = store.saves;
      notifier.stop();
      await sending;
      await pumpEventQueue();

      final ChatState state = container.read(chatProvider);
      expect(state.isSending, isFalse);
      expect(state.sendingConversationId, isNull);
      expect(state.messages.last.text, 'partial answer');
      expect(state.messages.last.isError, isFalse);
      expect(state.messages.last.status, MessageStatus.sent);
      expect(
        container.read(streamingAnswerProvider),
        isNull,
        reason: 'stopping clears the streaming answer',
      );
      expect(store.saves, savesBeforeStop + 1);
      expect(
        source.hasListener,
        isFalse,
        reason: 'stopping must cancel the underlying stream',
      );

      final List<Conversation> saved = store.loadAll();
      expect(saved.single.messages.last.text, 'partial answer');
    });

    test('with nothing streaming is a no-op', () async {
      final FakeAiGateway gateway = FakeAiGateway();
      final (
        ProviderContainer container,
        CountingConversationStore store,
      ) = await _containerWith(gateway);
      final ChatState before = container.read(chatProvider);
      final int savesBefore = store.saves;

      container.read(chatProvider.notifier).stop();
      await pumpEventQueue();

      expect(container.read(chatProvider), before);
      expect(store.saves, savesBefore);
    });

    test('a normal send works again after stop', () async {
      final StreamController<AiEvent> source = StreamController<AiEvent>();
      addTearDown(source.close);
      final FakeAiGateway gateway = FakeAiGateway(streamController: source);
      final (ProviderContainer container, _) = await _containerWith(gateway);
      final ChatNotifier notifier = container.read(chatProvider.notifier);

      final Future<void> first = notifier.send('first');
      await pumpEventQueue();
      source.add(const AiDelta(content: 'half'));
      await pumpEventQueue();
      notifier.stop();
      await first;

      gateway.streamController = null;
      gateway.reply = const AiReply(content: 'fresh answer');
      await notifier.send('second');

      final ChatState state = container.read(chatProvider);
      expect(state.isSending, isFalse);
      expect(state.messages.map((Message m) => m.text), <String>[
        'first',
        'half',
        'second',
        'fresh answer',
      ]);
    });
  });

  group('HomeScreen stop control', () {
    testWidgets('is visible only while the active answer streams', (
      WidgetTester tester,
    ) async {
      final StreamController<AiEvent> source = StreamController<AiEvent>();
      addTearDown(source.close);
      final FakeAiGateway gateway = FakeAiGateway(
        models: FakeAiService.widgetModels,
        streamController: source,
      );
      await pumpHomeScreen(
        tester,
        FakeAiService(models: FakeAiService.widgetModels),
        gateway: gateway,
      );

      final Finder stop = find.byWidgetPredicate(
        (Widget widget) =>
            widget is IconButton && widget.tooltip == enL10n.stopGenerating,
      );
      expect(stop, findsNothing);

      await tester.enterText(find.byType(TextField), 'hi');
      await tester.pump();
      await tester.tap(find.byIcon(Icons.send));
      await tester.pump();

      expect(stop, findsOneWidget);
      expect(find.byIcon(Icons.stop_circle_outlined), findsOneWidget);
      final Size stopSize = tester.getSize(stop);
      expect(stopSize.width, greaterThanOrEqualTo(48));
      expect(stopSize.height, greaterThanOrEqualTo(48));

      await tester.tap(stop);
      await tester.pump();

      expect(stop, findsNothing);
      expect(find.byIcon(Icons.send), findsOneWidget);
    });
  });
}

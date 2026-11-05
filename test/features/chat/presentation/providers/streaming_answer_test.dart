import 'dart:async';

import 'package:chat_ai_app/core/ai/domain/ai_error.dart';
import 'package:chat_ai_app/core/ai/domain/ai_types.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversation_providers.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/chat_provider.dart';
import 'package:chat_ai_app/features/chat/domain/entities/chat_state.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/streaming_answer.dart';
import 'package:chat_ai_app/features/chat/presentation/screens/home_screen.dart';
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

  group('streaming answer', () {
    test(
      'chat state is unchanged until the terminal while the answer grows',
      () async {
        final source = StreamController<AiEvent>();
        addTearDown(source.close);
        final (ProviderContainer container, _) = await _containerWith(
          FakeAiGateway(streamController: source),
        );
        final ChatNotifier notifier = container.read(chatProvider.notifier);

        final Future<void> sending = notifier.send('hi');
        await pumpEventQueue();
        final ChatState afterUserTurn = container.read(chatProvider);
        expect(afterUserTurn.messages, hasLength(1));

        source.add(const AiDelta(content: 'Hel'));
        await pumpEventQueue();
        expect(
          identical(container.read(chatProvider), afterUserTurn),
          isTrue,
          reason: 'a token must not replace ChatState',
        );
        expect(container.read(streamingAnswerProvider)?.text, 'Hel');

        source.add(const AiDelta(content: 'lo'));
        await pumpEventQueue();
        expect(
          identical(container.read(chatProvider), afterUserTurn),
          isTrue,
          reason: 'the transcript still holds only the user turn',
        );
        expect(container.read(streamingAnswerProvider)?.text, 'Hello');

        source.add(const AiFinished(finishReason: 'stop'));
        await sending;
        await pumpEventQueue();

        expect(container.read(streamingAnswerProvider), isNull);
        final ChatState state = container.read(chatProvider);
        expect(state.messages.last.text, 'Hello');
        expect(state.isSending, isFalse);
      },
    );

    test(
      'a successful stream writes once for the turn and once at the end',
      () async {
        final source = StreamController<AiEvent>();
        addTearDown(source.close);
        final (
          ProviderContainer container,
          CountingConversationStore store,
        ) = await _containerWith(FakeAiGateway(streamController: source));
        final ChatNotifier notifier = container.read(chatProvider.notifier);

        final Future<void> sending = notifier.send('hi');
        await pumpEventQueue();
        expect(store.saves, 1, reason: 'the user turn is persisted once');

        source.add(const AiDelta(content: 'par'));
        await pumpEventQueue();
        source.add(const AiDelta(content: 'tial'));
        await pumpEventQueue();
        expect(
          store.saves,
          1,
          reason: 'streamed chunks must not touch the disk',
        );

        source.add(const AiFinished(finishReason: 'stop'));
        await sending;
        await pumpEventQueue();
        expect(
          store.saves,
          2,
          reason: 'the terminal answer is written exactly once',
        );
      },
    );

    test('a failed stream writes exactly once at the terminal event', () async {
      final (
        ProviderContainer container,
        CountingConversationStore store,
      ) = await _containerWith(
        FakeAiGateway(
          error: const AiErrorException(
            AiError(AiErrorKind.server, message: 'boom'),
          ),
        ),
      );

      await container.read(chatProvider.notifier).send('hi');
      await pumpEventQueue();

      expect(store.saves, 2);
      expect(store.loadAll().single.messages.last.isError, isTrue);
      expect(container.read(streamingAnswerProvider), isNull);
    });

    test(
      'stop finalizes the partial answer and clears the stream buffer',
      () async {
        final source = StreamController<AiEvent>();
        addTearDown(source.close);
        final (
          ProviderContainer container,
          CountingConversationStore store,
        ) = await _containerWith(FakeAiGateway(streamController: source));
        final ChatNotifier notifier = container.read(chatProvider.notifier);

        final Future<void> sending = notifier.send('hi');
        await pumpEventQueue();
        source.add(const AiDelta(content: 'partial'));
        await pumpEventQueue();
        expect(container.read(streamingAnswerProvider)?.text, 'partial');

        notifier.stop();
        await sending;
        await pumpEventQueue();

        final ChatState state = container.read(chatProvider);
        expect(state.messages.last.text, 'partial');
        expect(state.messages.last.isError, isFalse);
        expect(state.sendingConversationId, isNull);
        expect(container.read(streamingAnswerProvider), isNull);
        expect(store.saves, 2);
        expect(store.loadAll().single.messages.last.text, 'partial');
      },
    );

    test('a second attach stops the request it replaces', () async {
      final StreamController<AiEvent> first = StreamController<AiEvent>();
      final StreamController<AiEvent> second = StreamController<AiEvent>();
      var firstCancelled = false;
      first.onCancel = () => firstCancelled = true;
      addTearDown(first.close);
      addTearDown(second.close);

      final ActiveRequest<AiEvent> request = ActiveRequest<AiEvent>();
      final StreamSubscription<AiEvent> firstSubscription = first.stream.listen(
        null,
      );
      final StreamSubscription<AiEvent> secondSubscription = second.stream
          .listen(null);
      final Completer<void> firstDone = Completer<void>();
      final Completer<void> secondDone = Completer<void>();

      request.attach(firstSubscription, 1, firstDone);
      request.attach(secondSubscription, 2, secondDone);

      expect(
        firstCancelled,
        isTrue,
        reason: 'the replaced subscription must be stopped, not leaked',
      );
      expect(
        firstDone.isCompleted,
        isTrue,
        reason: 'the replaced caller must be released',
      );
      expect(secondDone.isCompleted, isFalse);
      expect(request.owns(secondSubscription), isTrue);
      expect(request.owns(firstSubscription), isFalse);
    });

    testWidgets('switching threads hides another thread\'s streaming answer', (
      WidgetTester tester,
    ) async {
      final source = StreamController<AiEvent>();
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

      await sendMessage(tester, 'hi');
      source.add(const AiDelta(content: 'streaming text'));
      await settle(tester);
      expect(find.text('streaming text'), findsOneWidget);

      final ProviderContainer container = ProviderScope.containerOf(
        tester.element(find.byType(HomeScreen)),
      );
      final String firstId = container.read(chatProvider).activeId!;
      container.read(chatProvider.notifier).newConversation();
      await tester.pump();

      expect(
        find.text('streaming text'),
        findsNothing,
        reason: 'the active empty thread must not show another answer',
      );
      expect(find.text(enL10n.emptyTitle), findsOneWidget);
      expect(container.read(streamingAnswerProvider)?.conversationId, firstId);

      container.read(chatProvider.notifier).open(firstId);
      await tester.pump();
      expect(
        find.text('streaming text'),
        findsOneWidget,
        reason: 'the live answer reappears when its thread is active again',
      );

      source.add(const AiFinished(finishReason: 'stop'));
      await settle(tester);
      expect(container.read(streamingAnswerProvider), isNull);
      expect(container.read(chatProvider).messages.last.text, 'streaming text');
    });

    test('collects reasoning deltas into the bubble', () async {
      final gateway = FakeAiGateway(
        streamEvents: const <AiEvent>[
          AiDelta(reasoning: 'step one. '),
          AiDelta(reasoning: 'step two.'),
          AiDelta(content: 'done'),
          AiFinished(),
        ],
      );
      final (ProviderContainer container, _) = await _containerWith(gateway);

      await container.read(chatProvider.notifier).send('hi');

      final answer = container.read(chatProvider).messages.last;
      expect(answer.text, 'done');
      expect(answer.reasoning, 'step one. step two.');
    });

    testWidgets(
      'a background request reads as busy, the active one as stuck-in',
      (WidgetTester tester) async {
        final source = StreamController<AiEvent>();
        addTearDown(source.close);
        final gateway = FakeAiGateway(
          models: FakeAiService.widgetModels,
          streamController: source,
        );
        await pumpHomeScreen(
          tester,
          FakeAiService(models: FakeAiService.widgetModels),
          gateway: gateway,
        );

        await sendMessage(tester, 'hi');
        source.add(const AiDelta(content: 'working'));
        await settle(tester);

        final ProviderContainer container = ProviderScope.containerOf(
          tester.element(find.byType(HomeScreen)),
        );
        final String firstId = container.read(chatProvider).activeId!;
        container.read(chatProvider.notifier).newConversation();
        await tester.pump();

        // Background thread: the composer must explain itself rather than look
        // frozen, must refuse a second send, and must not offer stop.
        final Finder busySend = find.byTooltip(enL10n.generatingInAnotherChat);
        expect(busySend, findsOneWidget);
        final IconButton busyButton = tester.widget<IconButton>(
          find.ancestor(of: busySend, matching: find.byType(IconButton)).first,
        );
        expect(busyButton.onPressed, isNull);
        expect(find.byIcon(Icons.stop_circle_outlined), findsNothing);
        expect(
          find.byType(CircularProgressIndicator),
          findsNothing,
          reason: 'the spinner belongs to the thread that owns the request',
        );

        // Back on the owning thread: stop and spinner come back.
        container.read(chatProvider.notifier).open(firstId);
        await tester.pump();

        expect(tester.widget<IconButton>(sendButton()).onPressed, isNull);
        expect(
          tester.widget<IconButton>(sendButton()).tooltip,
          enL10n.sendMessage,
        );
        expect(find.byIcon(Icons.stop_circle_outlined), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);

        source.add(const AiFinished(finishReason: 'stop'));
        await settle(tester);
      },
    );
  });
}

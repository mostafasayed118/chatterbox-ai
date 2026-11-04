import 'dart:async';

import 'package:chat_ai_app/core/ai/domain/ai_service.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversation_providers.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/chat_provider.dart';
import 'package:chat_ai_app/features/chat/domain/entities/chat_state.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/streaming_answer.dart';
import 'package:chat_ai_app/features/chat/presentation/screens/home_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../helpers/chat_container.dart';
import '../../../../helpers/counting_conversation_store.dart';
import '../../../../helpers/fake_ai_service.dart';
import '../../../../helpers/home_harness.dart';
import '../../../../helpers/l10n.dart';

Future<(ProviderContainer, CountingConversationStore)> _containerWith(
  FakeAiService fake,
) async {
  final SharedPreferences prefs = await mockPreferences();
  final CountingConversationStore store = CountingConversationStore(prefs);
  final ProviderContainer container = await buildChatContainer(
    fake: fake,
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
        final source = StreamController<AiStreamEvent>();
        addTearDown(source.close);
        final (ProviderContainer container, _) = await _containerWith(
          FakeAiService(streamController: source),
        );
        final ChatNotifier notifier = container.read(chatProvider.notifier);

        final Future<void> sending = notifier.send('hi');
        await pumpEventQueue();
        final ChatState afterUserTurn = container.read(chatProvider);
        expect(afterUserTurn.messages, hasLength(1));

        source.add(const AiStreamEvent(contentDelta: 'Hel'));
        await pumpEventQueue();
        expect(
          identical(container.read(chatProvider), afterUserTurn),
          isTrue,
          reason: 'a token must not replace ChatState',
        );
        expect(container.read(streamingAnswerProvider)?.text, 'Hel');

        source.add(const AiStreamEvent(contentDelta: 'lo'));
        await pumpEventQueue();
        expect(
          identical(container.read(chatProvider), afterUserTurn),
          isTrue,
          reason: 'the transcript still holds only the user turn',
        );
        expect(container.read(streamingAnswerProvider)?.text, 'Hello');

        source.add(const AiStreamEvent(done: true, finishReason: 'stop'));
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
        final source = StreamController<AiStreamEvent>();
        addTearDown(source.close);
        final (
          ProviderContainer container,
          CountingConversationStore store,
        ) = await _containerWith(FakeAiService(streamController: source));
        final ChatNotifier notifier = container.read(chatProvider.notifier);

        final Future<void> sending = notifier.send('hi');
        await pumpEventQueue();
        expect(store.saves, 1, reason: 'the user turn is persisted once');

        source.add(const AiStreamEvent(contentDelta: 'par'));
        await pumpEventQueue();
        source.add(const AiStreamEvent(contentDelta: 'tial'));
        await pumpEventQueue();
        expect(
          store.saves,
          1,
          reason: 'streamed chunks must not touch the disk',
        );

        source.add(const AiStreamEvent(done: true, finishReason: 'stop'));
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
        FakeAiService(error: const AiException(AiErrorType.server, 'boom')),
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
        final source = StreamController<AiStreamEvent>();
        addTearDown(source.close);
        final (
          ProviderContainer container,
          CountingConversationStore store,
        ) = await _containerWith(FakeAiService(streamController: source));
        final ChatNotifier notifier = container.read(chatProvider.notifier);

        final Future<void> sending = notifier.send('hi');
        await pumpEventQueue();
        source.add(const AiStreamEvent(contentDelta: 'partial'));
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

    test(
      'the deltas carried by the terminal event reach the live bubble',
      () async {
        final source = StreamController<AiStreamEvent>();
        addTearDown(source.close);
        final (ProviderContainer container, _) = await _containerWith(
          FakeAiService(streamController: source),
        );
        final List<String?> seen = <String?>[];
        final ProviderSubscription<StreamingAnswer?> recorder = container
            .listen<StreamingAnswer?>(
              streamingAnswerProvider,
              (StreamingAnswer? previous, StreamingAnswer? next) =>
                  seen.add(next?.text),
              fireImmediately: true,
            );
        addTearDown(recorder.close);

        final Future<void> sending = container
            .read(chatProvider.notifier)
            .send('hi');
        await pumpEventQueue();
        source.add(const AiStreamEvent(contentDelta: 'Hel'));
        await pumpEventQueue();
        source.add(
          const AiStreamEvent(
            contentDelta: 'lo',
            done: true,
            finishReason: 'stop',
          ),
        );
        await sending;
        await pumpEventQueue();

        expect(
          seen,
          contains('Hello'),
          reason:
              'a stop at the terminal boundary must not lose the last delta',
        );
        expect(container.read(chatProvider).messages.last.text, 'Hello');
      },
    );

    test('a second attach stops the request it replaces', () async {
      final StreamController<AiStreamEvent> first =
          StreamController<AiStreamEvent>();
      final StreamController<AiStreamEvent> second =
          StreamController<AiStreamEvent>();
      var firstCancelled = false;
      first.onCancel = () => firstCancelled = true;
      addTearDown(first.close);
      addTearDown(second.close);

      final ActiveRequest<AiStreamEvent> request =
          ActiveRequest<AiStreamEvent>();
      final StreamSubscription<AiStreamEvent> firstSubscription = first.stream
          .listen(null);
      final StreamSubscription<AiStreamEvent> secondSubscription = second.stream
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
      final source = StreamController<AiStreamEvent>();
      addTearDown(source.close);
      await pumpHomeScreen(
        tester,
        FakeAiService(
          models: FakeAiService.widgetModels,
          streamController: source,
        ),
      );

      await sendMessage(tester, 'hi');
      source.add(const AiStreamEvent(contentDelta: 'streaming text'));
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

      source.add(const AiStreamEvent(done: true, finishReason: 'stop'));
      await settle(tester);
      expect(container.read(streamingAnswerProvider), isNull);
      expect(container.read(chatProvider).messages.last.text, 'streaming text');
    });
  });
}

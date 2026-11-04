import 'dart:async';

import 'package:chat_ai_app/core/ai/domain/advanced_settings.dart';
import 'package:chat_ai_app/core/ai/domain/ai_service.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/advanced_settings_provider.dart';
import 'package:chat_ai_app/core/storage/presentation/providers/settings_repository_provider.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversation_providers.dart';
import 'package:chat_ai_app/features/chat/domain/services/chat_history_window.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/chat_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../helpers/chat_container.dart';
import '../../../../helpers/counting_conversation_store.dart';
import '../../../../helpers/fake_ai_service.dart';
import '../../../../helpers/fake_settings_repository.dart';
import '../../../../helpers/home_harness.dart';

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

  group('terminal persistence', () {
    test(
      'streamed tokens do not write and the terminal event writes once',
      () async {
        final StreamController<AiStreamEvent> source =
            StreamController<AiStreamEvent>();
        addTearDown(source.close);
        final FakeAiService fake = FakeAiService(streamController: source);
        final (
          ProviderContainer container,
          CountingConversationStore store,
        ) = await _containerWith(fake);
        final ChatNotifier notifier = container.read(chatProvider.notifier);

        final Future<void> sending = notifier.send('hi');
        await pumpEventQueue();

        final int afterUserTurn = store.saves;
        expect(afterUserTurn, 1, reason: 'the user turn is persisted once');

        source.add(const AiStreamEvent(contentDelta: 'par'));
        await pumpEventQueue();
        source.add(const AiStreamEvent(contentDelta: 'tial'));
        await pumpEventQueue();
        expect(
          store.saves,
          afterUserTurn,
          reason: 'streaming chunks must not touch the disk',
        );

        source.add(const AiStreamEvent(done: true, finishReason: 'stop'));
        await sending;
        await pumpEventQueue();

        expect(
          store.saves,
          afterUserTurn + 1,
          reason: 'the terminal answer is written exactly once',
        );
        expect(store.loadAll().single.messages.last.text, 'partial');
      },
    );

    test('a failed answer writes exactly once at the terminal event', () async {
      final (
        ProviderContainer container,
        CountingConversationStore store,
      ) = await _containerWith(
        FakeAiService(error: const AiException(AiErrorType.server, 'boom')),
      );

      await container.read(chatProvider.notifier).send('hi');
      await pumpEventQueue();

      // One write for the user turn, one for the terminal error.
      expect(store.saves, 2);
      expect(store.loadAll().single.messages.last.isError, isTrue);
    });
  });

  group('bounded history', () {
    test('caps the turn count and keeps the newest user turn', () async {
      final FakeAiService fake = FakeAiService();
      final (ProviderContainer container, _) = await _containerWith(fake);
      final ChatNotifier notifier = container.read(chatProvider.notifier);

      for (var i = 0; i < 41; i++) {
        await notifier.send('turn $i');
      }

      final List<AiTurn> history = fake.calls.last.history;
      expect(history.length, lessThanOrEqualTo(40));
      expect(
        history.first.role,
        'user',
        reason: 'a user/assistant pair is never split',
      );
      expect(history.last.content, 'turn 40');
    });

    test('caps the character count and keeps the newest user turn', () async {
      final FakeAiService fake = FakeAiService();
      final (ProviderContainer container, _) = await _containerWith(fake);
      final ChatNotifier notifier = container.read(chatProvider.notifier);

      final String long = 'x' * 7000;
      for (var i = 0; i < 4; i++) {
        await notifier.send(long);
      }
      await notifier.send('newest question');

      final List<AiTurn> history = fake.calls.last.history;
      final int chars = history.fold<int>(
        0,
        (int sum, AiTurn turn) => sum + turn.content.length,
      );
      expect(chars, lessThanOrEqualTo(24000));
      expect(history.first.role, 'user');
      expect(history.last.content, 'newest question');
      expect(
        container.read(chatProvider).messages,
        hasLength(10),
        reason: 'trimming only affects the request, not the transcript',
      );
    });
  });

  group('ChatHistoryWindow boundaries', () {
    Message user(String text) => Message(text: text, role: MessageRole.user);
    Message ai(String text, {bool error = false}) => Message(
      text: text,
      role: MessageRole.assistant,
      status: error ? MessageStatus.error : MessageStatus.sent,
    );

    test('an empty transcript yields no turns', () {
      expect(ChatHistoryWindow.build(const <Message>[]), isEmpty);
    });

    test('an all-error transcript yields no turns', () {
      expect(
        ChatHistoryWindow.build(<Message>[
          ai('boom', error: true),
          ai('again', error: true),
        ]),
        isEmpty,
      );
    });

    test('a single message over the cap is still included', () {
      final turns = ChatHistoryWindow.build(<Message>[user('x' * 30000)]);

      expect(turns, hasLength(1));
      expect(turns.single.role, 'user');
    });

    test('a lone assistant answer over the cap is dropped as an orphan', () {
      expect(
        ChatHistoryWindow.build(<Message>[ai('x' * 30000)]),
        isEmpty,
        reason: 'a reply without its question must not be sent',
      );
    });

    test('a window that starts on an assistant drops that orphan', () {
      final turns = ChatHistoryWindow.build(<Message>[
        user('a' * 20000),
        ai('b' * 5000),
        user('newest question'),
        ai('newest answer'),
      ]);

      expect(turns.map((t) => t.role), <String>['user', 'assistant']);
      expect(turns.first.content, 'newest question');
      expect(turns.last.content, 'newest answer');
    });
  });

  group('composer input bound', () {
    testWidgets('the field allows the default one-million-character cap', (
      WidgetTester tester,
    ) async {
      await pumpHomeScreen(
        tester,
        FakeAiService(models: FakeAiService.widgetModels),
      );
      await tester.pump();

      final Finder finder = find.byType(TextField);
      expect(
        tester.widget<TextField>(finder).maxLength,
        AdvancedSettings.defaults.maxInputChars,
      );

      await tester.enterText(finder, 'a' * 8500);
      await tester.pump();

      expect(tester.widget<TextField>(finder).controller!.text.length, 8500);
    });

    testWidgets('a configured input cap truncates the paste', (
      WidgetTester tester,
    ) async {
      await pumpHomeScreen(
        tester,
        FakeAiService(models: FakeAiService.widgetModels),
        extraOverrides: <Override>[
          settingsRepositoryProvider.overrideWithValue(
            FakeSettingsRepository(<String, Object?>{
              AdvancedSettingsNotifier.storageKey:
                  const AdvancedSettings(maxInputChars: 8000).toJson(),
            }),
          ),
        ],
      );
      await tester.pump();

      final Finder finder = find.byType(TextField);
      expect(tester.widget<TextField>(finder).maxLength, 8000);

      await tester.enterText(finder, 'a' * 8500);
      await tester.pump();

      expect(tester.widget<TextField>(finder).controller!.text.length, 8000);
    });
  });
}

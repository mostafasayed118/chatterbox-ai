import 'dart:async';

import 'package:chat_ai_app/core/ai/domain/advanced_settings.dart';
import 'package:chat_ai_app/core/ai/domain/ai_error.dart';
import 'package:chat_ai_app/core/ai/domain/ai_types.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/advanced_settings_provider.dart';
import 'package:chat_ai_app/core/storage/presentation/providers/settings_repository_provider.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversation_providers.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/chat_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../helpers/chat_container.dart';
import '../../../../helpers/counting_conversation_store.dart';
import '../../../../helpers/fake_ai_gateway.dart';
import '../../../../helpers/fake_ai_service.dart';
import '../../../../helpers/fake_settings_repository.dart';
import '../../../../helpers/home_harness.dart';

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

  group('terminal persistence', () {
    test(
      'streamed tokens do not write and the terminal event writes once',
      () async {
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

        final int afterUserTurn = store.saves;
        expect(afterUserTurn, 1, reason: 'the user turn is persisted once');

        source.add(const AiDelta(content: 'par'));
        await pumpEventQueue();
        source.add(const AiDelta(content: 'tial'));
        await pumpEventQueue();
        expect(
          store.saves,
          afterUserTurn,
          reason: 'streaming chunks must not touch the disk',
        );

        source.add(const AiFinished(finishReason: 'stop'));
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
        FakeAiGateway(
          error: const AiErrorException(AiError(AiErrorKind.server)),
        ),
      );

      await container.read(chatProvider.notifier).send('hi');
      await pumpEventQueue();

      // One write for the user turn, one for the terminal error.
      expect(store.saves, 2);
      expect(store.loadAll().single.messages.last.isError, isTrue);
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

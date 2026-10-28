import 'dart:convert';

import 'package:chat_ai_app/core/ai/domain/ai_model.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/ai_providers.dart';
import 'package:chat_ai_app/core/ai/domain/ai_service.dart';
import 'package:chat_ai_app/core/ai/domain/api_config.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/max_tokens_provider.dart';
import 'package:chat_ai_app/core/ai/data/river/river_ai_service.dart';
import 'package:chat_ai_app/features/chat/data/datasources/prefs_conversation_store.dart';
import 'package:chat_ai_app/core/data/keys/memory_key_store.dart';
import 'package:chat_ai_app/core/presentation/providers/key_store_providers.dart';
import 'package:chat_ai_app/core/presentation/providers/storage_providers.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversation_providers.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/chat_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../helpers/chat_container.dart';
import '../../../../helpers/fake_ai_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ChatNotifier output budget', () {
    for (final int value in <int>[512, 1024, 2048, 4096]) {
      test('a stored $value budget reaches the backend', () async {
        final SharedPreferences prefs = await mockPreferences();
        await prefs.setInt(MaxTokensNotifier.storageKey, value);
        final FakeAiService fake = FakeAiService();
        final ProviderContainer container = await buildChatContainer(
          fake: fake,
          prefs: prefs,
        );

        await container.read(chatProvider.notifier).send('hello');

        expect(fake.lastMaxTokens, value);
      });
    }

    test('an unset budget sends the default', () async {
      final FakeAiService fake = FakeAiService();
      final ProviderContainer container = await buildChatContainer(fake: fake);

      await container.read(chatProvider.notifier).send('hello');

      expect(fake.lastMaxTokens, AiDefaults.maxTokens);
    });

    test('an unknown stored budget sends the default', () async {
      final SharedPreferences prefs = await mockPreferences();
      await prefs.setInt(MaxTokensNotifier.storageKey, 999);
      final FakeAiService fake = FakeAiService();
      final ProviderContainer container = await buildChatContainer(
        fake: fake,
        prefs: prefs,
      );

      await container.read(chatProvider.notifier).send('hello');

      expect(fake.lastMaxTokens, AiDefaults.maxTokens);
    });

    test('changing the budget affects only the next request', () async {
      final FakeAiService fake = FakeAiService();
      final ProviderContainer container = await buildChatContainer(fake: fake);

      await container.read(chatProvider.notifier).send('first');
      expect(
        await container.read(maxTokensProvider.notifier).select(4096),
        isTrue,
      );
      await container.read(chatProvider.notifier).send('second');

      expect(fake.calls.first.maxTokens, AiDefaults.maxTokens);
      expect(fake.calls.last.maxTokens, 4096);
    });
  });

  group('the selected budget reaches the HTTP body', () {
    for (final int value in <int>[512, 1024, 2048, 4096]) {
      test('$value is encoded as max_tokens', () async {
        String? body;
        final RiverAiService service = RiverAiService(
          config: const ApiConfig(
            baseUrl: 'https://api.river.ai/v1',
            apiKey: 'test-key',
          ),
          httpClient: MockClient.streaming((
            http.BaseRequest request,
            http.ByteStream bodyStream,
          ) async {
            body = request is http.Request ? request.body : null;
            return http.StreamedResponse(
              Stream<List<int>>.value(utf8.encode('data: [DONE]\n\n')),
              200,
            );
          }),
        );
        addTearDown(service.dispose);

        final SharedPreferences prefs = await mockPreferences();
        await prefs.setInt(MaxTokensNotifier.storageKey, value);
        final ProviderContainer container = ProviderContainer(
          overrides: <Override>[
            sharedPreferencesProvider.overrideWithValue(prefs),
            conversationStoreProvider.overrideWithValue(
              PrefsConversationStore(prefs),
            ),
            keyStoreProvider.overrideWithValue(MemoryKeyStore()),
            aiServiceProvider.overrideWithValue(service),
            aiModelsProvider.overrideWith((ref) => const <AiModel>[]),
          ],
        );
        addTearDown(container.dispose);

        await container.read(chatProvider.notifier).send('hello');

        final Map<String, dynamic> decoded =
            jsonDecode(body!) as Map<String, dynamic>;
        expect(decoded['max_tokens'], value);
        expect(decoded['stream'], isTrue);
      });
    }
  });
}

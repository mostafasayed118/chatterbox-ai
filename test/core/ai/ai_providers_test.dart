import 'package:chat_ai_app/core/ai/ai_model.dart';
import 'package:chat_ai_app/core/ai/ai_providers.dart';
import 'package:chat_ai_app/core/ai/ai_service.dart';
import 'package:chat_ai_app/core/ai/api_config.dart';
import 'package:chat_ai_app/core/ai/river_ai_service.dart';
import 'package:chat_ai_app/core/storage/key_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_ai_service.dart';

Future<SharedPreferences> _prefsWith(Map<String, Object> values) async {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

ProviderContainer _containerWith(
  SharedPreferences prefs, {
  AiService? service,
  KeyStore? keyStore,
}) {
  return ProviderContainer(
    overrides: <Override>[
      sharedPreferencesProvider.overrideWithValue(prefs),
      if (keyStore != null) keyStoreProvider.overrideWithValue(keyStore),
      if (service != null) aiServiceProvider.overrideWithValue(service),
    ],
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  ProviderContainer? container;

  tearDown(() {
    container?.dispose();
    container = null;
  });

  group('apiKeyProvider', () {
    test('persists the key through the key store, not preferences', () async {
      final SharedPreferences prefs = await _prefsWith(<String, Object>{});
      final MemoryKeyStore keyStore = MemoryKeyStore();
      container = _containerWith(prefs, keyStore: keyStore);

      await container!.read(apiKeyProvider.notifier).save('stored-key');
      expect(container!.read(apiKeyProvider), 'stored-key');
      expect(keyStore.value, 'stored-key');
      expect(
        prefs.getString('ai.api_key'),
        isNull,
        reason: 'the key must never be written to plaintext preferences',
      );

      // A restart re-reads the key from secure storage via main()'s override.
      final ProviderContainer second = ProviderContainer(
        overrides: <Override>[
          sharedPreferencesProvider.overrideWithValue(prefs),
          keyStoreProvider.overrideWithValue(keyStore),
          initialApiKeyProvider.overrideWithValue(keyStore.value ?? ''),
        ],
      );
      addTearDown(second.dispose);
      expect(
        second.read(apiKeyProvider),
        'stored-key',
        reason: 'the key must survive a restart',
      );
    });

    test(
      'falls back to ApiConfig.environmentApiKey when nothing is stored',
      () async {
        final SharedPreferences prefs = await _prefsWith(<String, Object>{});
        container = _containerWith(prefs);

        expect(container!.read(apiKeyProvider), ApiConfig.environmentApiKey);
      },
    );

    test('ignores a whitespace-only stored key', () async {
      // The persisted key name is part of the provider contract.
      final SharedPreferences prefs = await _prefsWith(<String, Object>{
        'ai.api_key': '   ',
      });
      container = _containerWith(prefs);

      expect(container!.read(apiKeyProvider), ApiConfig.environmentApiKey);
    });

    test('clear removes the stored key', () async {
      final SharedPreferences prefs = await _prefsWith(<String, Object>{});
      container = _containerWith(prefs);

      await container!.read(apiKeyProvider.notifier).save('stored-key');
      await container!.read(apiKeyProvider.notifier).clear();

      expect(container!.read(apiKeyProvider), isEmpty);

      final ProviderContainer second = _containerWith(prefs);
      addTearDown(second.dispose);
      expect(second.read(apiKeyProvider), ApiConfig.environmentApiKey);
    });
  });

  group('baseUrlProvider', () {
    test('falls back to ApiConfig.environmentBaseUrl', () async {
      final SharedPreferences prefs = await _prefsWith(<String, Object>{});
      container = _containerWith(prefs);

      expect(container!.read(baseUrlProvider), ApiConfig.environmentBaseUrl);
    });

    test('exposes a base url that was saved', () async {
      final SharedPreferences prefs = await _prefsWith(<String, Object>{});
      container = _containerWith(prefs);

      await container!
          .read(baseUrlProvider.notifier)
          .save('https://proxy.example/v1');

      expect(container!.read(baseUrlProvider), 'https://proxy.example/v1');
    });

    test('strips trailing slashes when saving', () async {
      final SharedPreferences prefs = await _prefsWith(<String, Object>{});
      container = _containerWith(prefs);

      await container!
          .read(baseUrlProvider.notifier)
          .save('https://proxy.example/v1///');

      expect(container!.read(baseUrlProvider), 'https://proxy.example/v1');
    });
  });

  group('selectedModelProvider', () {
    test('defaults to AiModel.defaultId when nothing is stored', () async {
      final SharedPreferences prefs = await _prefsWith(<String, Object>{});
      container = _containerWith(prefs);

      expect(container!.read(selectedModelProvider), AiModel.defaultId);
    });

    test('select updates the state and persists the choice', () async {
      final SharedPreferences prefs = await _prefsWith(<String, Object>{});
      container = _containerWith(prefs);

      await container!
          .read(selectedModelProvider.notifier)
          .select('zai-org/GLM-5.3-Flash');

      expect(container!.read(selectedModelProvider), 'zai-org/GLM-5.3-Flash');

      final ProviderContainer second = _containerWith(prefs);
      addTearDown(second.dispose);
      expect(
        second.read(selectedModelProvider),
        'zai-org/GLM-5.3-Flash',
        reason: 'the chosen model must survive a restart',
      );
    });
  });

  group('apiConfigProvider', () {
    test('combines the base url and the api key', () async {
      final SharedPreferences prefs = await _prefsWith(<String, Object>{});
      container = _containerWith(prefs);

      await container!.read(apiKeyProvider.notifier).save('abc');
      await container!
          .read(baseUrlProvider.notifier)
          .save('https://proxy.example/v1');

      final ApiConfig config = container!.read(apiConfigProvider);
      expect(config.baseUrl, 'https://proxy.example/v1');
      expect(config.apiKey, 'abc');
      expect(config.hasApiKey, isTrue);
    });

    test(
      'falls back to the environment values when nothing is stored',
      () async {
        final SharedPreferences prefs = await _prefsWith(<String, Object>{});
        container = _containerWith(prefs);

        final ApiConfig config = container!.read(apiConfigProvider);
        expect(config.baseUrl, ApiConfig.environmentBaseUrl);
        expect(config.apiKey, ApiConfig.environmentApiKey);
      },
    );
  });

  group('aiServiceProvider', () {
    test('builds a RiverAiService', () async {
      final SharedPreferences prefs = await _prefsWith(<String, Object>{});
      container = _containerWith(prefs);

      expect(container!.read(aiServiceProvider), isA<RiverAiService>());
    });

    test('releasing the container releases the service', () async {
      final SharedPreferences prefs = await _prefsWith(<String, Object>{});
      final ProviderContainer local = _containerWith(prefs);

      expect(local.read(aiServiceProvider), isA<RiverAiService>());
      expect(local.dispose, returnsNormally);
    });
  });

  group('aiModelsProvider', () {
    test('resolves the models through the AiService', () async {
      final SharedPreferences prefs = await _prefsWith(<String, Object>{});
      final FakeAiService fake = FakeAiService(
        models: const <AiModel>[AiModel(id: 'fake/model')],
      );
      container = _containerWith(prefs, service: fake);

      final List<AiModel> models = await container!.read(
        aiModelsProvider.future,
      );

      expect(models, hasLength(1));
      expect(models.single.id, 'fake/model');
      expect(fake.listModelsCalls, 1);
    });

    test('refetches when the api key changes', () async {
      final SharedPreferences prefs = await _prefsWith(<String, Object>{});
      final ServiceCallCounter counter = ServiceCallCounter();
      const List<AiModel> served = <AiModel>[AiModel(id: 'fake/model')];
      final ProviderContainer local = ProviderContainer(
        overrides: <Override>[
          sharedPreferencesProvider.overrideWithValue(prefs),
          aiServiceProvider.overrideWith((ref) {
            ref.watch(apiConfigProvider);
            return FakeAiService(counter: counter, models: served);
          }),
        ],
      );
      addTearDown(local.dispose);

      await local.read(aiModelsProvider.future);
      expect(counter.listModelsCalls, 1);

      await local.read(apiKeyProvider.notifier).save('new-key');
      await local.read(aiModelsProvider.future);

      expect(
        counter.listModelsCalls,
        2,
        reason: 'the model list is refetched whenever the credentials change',
      );
    });
  });
}

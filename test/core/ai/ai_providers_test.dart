import 'package:chat_ai_app/core/ai/ai_model.dart';
import 'package:chat_ai_app/core/ai/ai_providers.dart';
import 'package:chat_ai_app/core/ai/ai_service.dart';
import 'package:chat_ai_app/core/ai/api_config.dart';
import 'package:chat_ai_app/core/ai/river_ai_service.dart';
import 'package:chat_ai_app/core/storage/key_store.dart';
import 'package:chat_ai_app/core/storage/storage_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_ai_service.dart';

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
      keyStoreProvider.overrideWithValue(keyStore ?? MemoryKeyStore()),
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

    test('clear removes the legacy copy and tombstones the removal', () async {
      final SharedPreferences prefs = await _prefsWith(<String, Object>{
        'ai.api_key': 'rv_legacy',
      });
      container = _containerWith(prefs);

      await container!.read(apiKeyProvider.notifier).clear();

      expect(prefs.getString(SecureKeyStore.legacyPreferencesKey), isNull);
      expect(prefs.getBool(SecureKeyStore.clearedPreferencesKey), isTrue);
      expect(container!.read(apiKeyProvider), isEmpty);
    });

    test('saving a new key clears the removal tombstone', () async {
      final SharedPreferences prefs = await _prefsWith(<String, Object>{
        SecureKeyStore.clearedPreferencesKey: true,
      });
      container = _containerWith(prefs);

      await container!.read(apiKeyProvider.notifier).save('rv_new');

      expect(
        prefs.getBool(SecureKeyStore.clearedPreferencesKey),
        isNull,
        reason: 'a freshly saved key must survive the next launch',
      );
    });

    test('reports a failed secure write and exposes the signal', () async {
      final SharedPreferences prefs = await _prefsWith(<String, Object>{});
      container = _containerWith(prefs, keyStore: _FailingKeyStore());

      final bool stored = await container!
          .read(apiKeyProvider.notifier)
          .save('stored-key');

      expect(stored, isFalse);
      expect(
        container!.read(apiKeyProvider),
        'stored-key',
        reason: 'the key must still work for this session',
      );
      expect(container!.read(keyStorageFailedProvider), isTrue);
      expect(prefs.getString('ai.api_key'), isNull);
    });

    test('a confirmed secure write clears the failure signal', () async {
      final SharedPreferences prefs = await _prefsWith(<String, Object>{});
      container = ProviderContainer(
        overrides: <Override>[
          sharedPreferencesProvider.overrideWithValue(prefs),
          keyStoreProvider.overrideWithValue(MemoryKeyStore()),
          initialKeyStorageFailedProvider.overrideWithValue(true),
        ],
      );

      expect(container!.read(keyStorageFailedProvider), isTrue);

      final bool stored = await container!
          .read(apiKeyProvider.notifier)
          .save('fresh-key');

      expect(stored, isTrue);
      expect(container!.read(keyStorageFailedProvider), isFalse);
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

      final BaseUrlSaveResult result = await container!
          .read(baseUrlProvider.notifier)
          .save('https://proxy.example/v1', confirmOriginChange: true);

      expect(result.saved, isTrue);
      expect(container!.read(baseUrlProvider), 'https://proxy.example/v1');
    });

    test('strips trailing slashes when saving', () async {
      final SharedPreferences prefs = await _prefsWith(<String, Object>{});
      container = _containerWith(prefs);

      await container!
          .read(baseUrlProvider.notifier)
          .save('https://proxy.example/v1///', confirmOriginChange: true);

      expect(container!.read(baseUrlProvider), 'https://proxy.example/v1');
    });

    test('refuses a cross-origin change without confirmation', () async {
      final SharedPreferences prefs = await _prefsWith(<String, Object>{});
      container = _containerWith(prefs);

      final BaseUrlSaveResult result = await container!
          .read(baseUrlProvider.notifier)
          .save('https://evil.example/v1');

      expect(result.saved, isFalse);
      expect(result.error, isNull);
      expect(result.pendingOrigin, Uri.parse('https://evil.example/v1'));
      expect(container!.read(baseUrlProvider), ApiConfig.environmentBaseUrl);
      expect(prefs.getString(BaseUrlNotifier.storageKey), isNull);
    });

    test('writes a cross-origin change once confirmed', () async {
      final SharedPreferences prefs = await _prefsWith(<String, Object>{});
      container = _containerWith(prefs);

      final BaseUrlSaveResult result = await container!
          .read(baseUrlProvider.notifier)
          .save('https://proxy.example/v1', confirmOriginChange: true);

      expect(result.saved, isTrue);
      expect(container!.read(baseUrlProvider), 'https://proxy.example/v1');
      expect(
        prefs.getString(BaseUrlNotifier.storageKey),
        'https://proxy.example/v1',
      );
    });

    test('a same-origin path change needs no confirmation', () async {
      final SharedPreferences prefs = await _prefsWith(<String, Object>{});
      container = _containerWith(prefs);

      final BaseUrlSaveResult result = await container!
          .read(baseUrlProvider.notifier)
          .save('https://api.river.ai/v2');

      expect(result.saved, isTrue);
      expect(container!.read(baseUrlProvider), 'https://api.river.ai/v2');
    });

    test('a reset needs confirmation when it changes origin', () async {
      final SharedPreferences prefs = await _prefsWith(<String, Object>{});
      container = _containerWith(prefs);
      await container!
          .read(baseUrlProvider.notifier)
          .save('https://proxy.example/v1', confirmOriginChange: true);

      final BaseUrlSaveResult refused = await container!
          .read(baseUrlProvider.notifier)
          .save('');

      expect(refused.saved, isFalse);
      expect(refused.pendingOrigin, Uri.parse(ApiConfig.environmentBaseUrl));
      expect(container!.read(baseUrlProvider), 'https://proxy.example/v1');

      final BaseUrlSaveResult confirmed = await container!
          .read(baseUrlProvider.notifier)
          .save('', confirmOriginChange: true);

      expect(confirmed.saved, isTrue);
      expect(container!.read(baseUrlProvider), ApiConfig.environmentBaseUrl);
    });

    test('keyStoreProvider fails loudly when not overridden', () {
      final ProviderContainer bare = ProviderContainer();
      addTearDown(bare.dispose);

      expect(() => bare.read(keyStoreProvider), throwsUnimplementedError);
    });

    test('ignores and removes an invalid stored url', () async {
      final SharedPreferences prefs = await _prefsWith(<String, Object>{
        BaseUrlNotifier.storageKey: 'http://evil.example/v1',
      });
      container = _containerWith(prefs);

      expect(
        container!.read(baseUrlProvider),
        ApiConfig.resolvedEnvironmentBaseUrl,
        reason: 'a legacy/stored value that fails the policy must not be used',
      );

      await Future<void>.delayed(Duration.zero);
      expect(prefs.getString(BaseUrlNotifier.storageKey), isNull);
    });

    test('normalizes a valid stored url once', () async {
      final SharedPreferences prefs = await _prefsWith(<String, Object>{
        BaseUrlNotifier.storageKey: 'https://proxy.example/v1///',
      });
      container = _containerWith(prefs);

      expect(container!.read(baseUrlProvider), 'https://proxy.example/v1');
    });
  });

  group('baseUrlProvider validation', () {
    test('accepts and normalizes a valid https URL', () async {
      final SharedPreferences prefs = await _prefsWith(<String, Object>{});
      container = _containerWith(prefs);

      final BaseUrlSaveResult result = await container!
          .read(baseUrlProvider.notifier)
          .save('https://api.river.ai/v1/');

      expect(result.saved, isTrue);
      expect(container!.read(baseUrlProvider), 'https://api.river.ai/v1');
      expect(
        prefs.getString(BaseUrlNotifier.storageKey),
        'https://api.river.ai/v1',
      );
    });

    test('an empty input resets to the build-time default', () async {
      final SharedPreferences prefs = await _prefsWith(<String, Object>{});
      container = _containerWith(prefs);
      await container!
          .read(baseUrlProvider.notifier)
          .save('https://proxy.example/v1', confirmOriginChange: true);

      final BaseUrlSaveResult result = await container!
          .read(baseUrlProvider.notifier)
          .save('   ', confirmOriginChange: true);

      expect(result.saved, isTrue);
      expect(container!.read(baseUrlProvider), ApiConfig.environmentBaseUrl);
      expect(prefs.getString(BaseUrlNotifier.storageKey), isNull);
    });

    for (final (String input, BaseUrlError expected)
        in <(String, BaseUrlError)>[
          ('http://api.river.ai/v1', BaseUrlError.insecureScheme),
          ('http://evil.example/v1', BaseUrlError.insecureScheme),
          ('http://localhost.evil.example/v1', BaseUrlError.insecureScheme),
          (
            'https://user:pass@api.river.ai/v1',
            BaseUrlError.userInfoNotAllowed,
          ),
          ('https://user@api.river.ai/v1', BaseUrlError.userInfoNotAllowed),
          ('https://api.river.ai/v1?key=x', BaseUrlError.fragmentNotAllowed),
          ('https://api.river.ai/v1#frag', BaseUrlError.fragmentNotAllowed),
          ('https:///v1', BaseUrlError.missingHost),
          ('api.river.ai/v1', BaseUrlError.invalidUrl),
        ]) {
      test('rejects $input without changing state', () async {
        final SharedPreferences prefs = await _prefsWith(<String, Object>{});
        container = _containerWith(prefs);
        await container!
            .read(baseUrlProvider.notifier)
            .save('https://proxy.example/v1', confirmOriginChange: true);

        final BaseUrlSaveResult result = await container!
            .read(baseUrlProvider.notifier)
            .save(input);

        expect(result.error, expected);
        expect(result.saved, isFalse);
        expect(container!.read(baseUrlProvider), 'https://proxy.example/v1');
        expect(
          prefs.getString(BaseUrlNotifier.storageKey),
          'https://proxy.example/v1',
        );
      });
    }

    for (final String loopback in <String>[
      'http://localhost:8080/v1',
      'http://127.0.0.1:11434/v1',
    ]) {
      test(
        'accepts the documented loopback development URL $loopback',
        () async {
          final SharedPreferences prefs = await _prefsWith(<String, Object>{});
          container = _containerWith(prefs);

          final BaseUrlSaveResult result = await container!
              .read(baseUrlProvider.notifier)
              .save(loopback, confirmOriginChange: true);

          expect(result.saved, isTrue);
          expect(container!.read(baseUrlProvider), loopback);
        },
      );
    }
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
          .save('https://proxy.example/v1', confirmOriginChange: true);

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
          keyStoreProvider.overrideWithValue(MemoryKeyStore()),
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

/// A key store whose secure write always fails.
class _FailingKeyStore extends MemoryKeyStore {
  @override
  Future<bool> write(String value) async => false;
}

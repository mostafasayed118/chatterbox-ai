import 'dart:async';

import 'package:chat_ai_app/core/ai/domain/ai_error.dart';
import 'package:chat_ai_app/core/ai/domain/ai_gateway.dart';
import 'package:chat_ai_app/core/ai/domain/api_config.dart';
import 'package:chat_ai_app/core/ai/data/river/river_ai_service.dart';
import 'package:chat_ai_app/core/ai/domain/ai_model.dart';
import 'package:chat_ai_app/core/ai/domain/ai_service.dart';
import 'package:chat_ai_app/core/ai/domain/base_url.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/ai_providers.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/effective_model_provider.dart';
import 'package:chat_ai_app/core/domain/ports/key_store.dart';
import 'package:chat_ai_app/core/data/keys/key_preferences.dart';
import 'package:chat_ai_app/core/data/keys/secure_key_store.dart';
import 'package:chat_ai_app/core/data/keys/memory_key_store.dart';
import 'package:chat_ai_app/core/presentation/providers/key_store_providers.dart';
import 'package:chat_ai_app/core/presentation/providers/storage_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// The platform store is already pinned by shared_preferences; importing it
// directly in a test is what lets us fail an individual platform write.
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

import '../../../../helpers/fake_ai_gateway.dart';

Future<SharedPreferences> _prefsWith(Map<String, Object> values) async {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

/// Preferences whose platform writes can be made to fail on demand.
///
/// [SharedPreferences] updates its cache before the platform call, so only the
/// returned bool reveals the failure; this store exercises exactly that path.
class _ControllablePrefsStore extends InMemorySharedPreferencesStore {
  _ControllablePrefsStore(super.data) : super.withData();

  bool failWrites = false;
  bool failRemovals = false;

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (failWrites) return false;
    return super.setValue(valueType, key, value);
  }

  @override
  Future<bool> remove(String key) async {
    if (failRemovals) return false;
    return super.remove(key);
  }
}

Future<(SharedPreferences, _ControllablePrefsStore)> _prefsWithFailures(
  Map<String, Object> values,
) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final _ControllablePrefsStore store =
      _ControllablePrefsStore(<String, Object>{
        for (final MapEntry<String, Object> entry in values.entries)
          'flutter.${entry.key}': entry.value,
      });
  SharedPreferencesStorePlatform.instance = store;
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  return (prefs, store);
}

/// Simulates the next launch reading what actually reached the platform store.
Future<SharedPreferences> _restartPreferences() async {
  SharedPreferences.resetStatic();
  return SharedPreferences.getInstance();
}

ProviderContainer _containerWith(
  SharedPreferences prefs, {
  AiService? service,
  AiGateway? gateway,
  KeyStore? keyStore,
}) {
  return ProviderContainer(
    overrides: <Override>[
      sharedPreferencesProvider.overrideWithValue(prefs),
      keyStoreProvider.overrideWithValue(keyStore ?? MemoryKeyStore()),
      keyPreferencesProvider.overrideWithValue(KeyPreferences(prefs)),
      // The real adapter: these containers exercise `aiServiceProvider`
      // itself, so the factory must build the production service.
      aiServiceFactoryProvider.overrideWithValue(
        (ApiConfig config) => RiverAiService(config: config),
      ),
      if (service != null) aiServiceProvider.overrideWithValue(service),
      if (gateway != null) aiGatewayProvider.overrideWithValue(gateway),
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
          keyPreferencesProvider.overrideWithValue(KeyPreferences(prefs)),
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

  group('api-key trimming', () {
    test(
      'trims a padded initial key before the request config sees it',
      () async {
        final SharedPreferences prefs = await _prefsWith(<String, Object>{});
        container = ProviderContainer(
          overrides: <Override>[
            sharedPreferencesProvider.overrideWithValue(prefs),
            keyStoreProvider.overrideWithValue(MemoryKeyStore()),
            initialApiKeyProvider.overrideWithValue('  rv_padded  '),
          ],
        );

        expect(container!.read(apiKeyProvider), 'rv_padded');
        final ApiConfig config = container!.read(apiConfigProvider);
        expect(config.apiKey, 'rv_padded');
        expect(config.hasApiKey, isTrue);
      },
    );
  });

  group('api-key removal durability', () {
    test(
      'clear returns true only after delete, legacy and tombstone',
      () async {
        final SharedPreferences prefs = await _prefsWith(<String, Object>{
          'ai.api_key': 'rv_legacy',
        });
        final MemoryKeyStore store = MemoryKeyStore('rv_current');
        container = _containerWith(prefs, keyStore: store);

        final bool cleared =
            await container!.read(apiKeyProvider.notifier).clear();

        expect(cleared, isTrue);
        expect(store.value, isNull);
        expect(prefs.getString(SecureKeyStore.legacyPreferencesKey), isNull);
        expect(prefs.getBool(SecureKeyStore.clearedPreferencesKey), isTrue);
        expect(container!.read(keyStorageFailedProvider), isFalse);
      },
    );

    test('clear returns false when the secure delete stays behind', () async {
      final SharedPreferences prefs = await _prefsWith(<String, Object>{});
      container = _containerWith(
        prefs,
        keyStore: _StickyKeyStore('rv_residual'),
      );

      final bool cleared =
          await container!.read(apiKeyProvider.notifier).clear();

      expect(cleared, isFalse);
      expect(container!.read(keyStorageFailedProvider), isTrue);
      expect(
        prefs.getBool(SecureKeyStore.clearedPreferencesKey),
        isTrue,
        reason: 'the user decision still wins on the next launch',
      );
    });

    test('clear returns false when the tombstone write fails', () async {
      final (
        SharedPreferences prefs,
        _ControllablePrefsStore store,
      ) = await _prefsWithFailures(<String, Object>{});
      store.failWrites = true;
      container = _containerWith(prefs, keyStore: MemoryKeyStore('rv_key'));

      final bool cleared =
          await container!.read(apiKeyProvider.notifier).clear();

      expect(cleared, isFalse);
      expect(container!.read(keyStorageFailedProvider), isTrue);
    });

    test('save returns false when the write does not read back', () async {
      final SharedPreferences prefs = await _prefsWith(<String, Object>{});
      container = _containerWith(prefs, keyStore: _UnpersistedKeyStore());

      final bool saved = await container!
          .read(apiKeyProvider.notifier)
          .save('rv_new');

      expect(saved, isFalse);
      expect(container!.read(keyStorageFailedProvider), isTrue);
      expect(
        container!.read(apiKeyProvider),
        'rv_new',
        reason: 'the key still works for this session',
      );
    });

    test(
      'a failed tombstone removal falls back to false so the next launch keeps'
      ' the saved key',
      () async {
        final (
          SharedPreferences prefs,
          _ControllablePrefsStore store,
        ) = await _prefsWithFailures(<String, Object>{
          SecureKeyStore.clearedPreferencesKey: true,
        });
        store.failRemovals = true;
        final MemoryKeyStore keyStore = MemoryKeyStore();
        container = _containerWith(prefs, keyStore: keyStore);

        final bool saved = await container!
            .read(apiKeyProvider.notifier)
            .save('rv_new');

        expect(saved, isTrue);
        expect(keyStore.value, 'rv_new');

        final SharedPreferences restarted = await _restartPreferences();
        expect(
          restarted.getBool(SecureKeyStore.clearedPreferencesKey) ?? false,
          isFalse,
          reason: 'a false tombstone means the verified save must win',
        );
      },
    );

    test(
      'save reports failure when prefs cannot record the tombstone',
      () async {
        final (
          SharedPreferences prefs,
          _ControllablePrefsStore store,
        ) = await _prefsWithFailures(<String, Object>{
          SecureKeyStore.clearedPreferencesKey: true,
        });
        store.failRemovals = true;
        store.failWrites = true;
        container = _containerWith(prefs, keyStore: MemoryKeyStore());

        final bool saved = await container!
            .read(apiKeyProvider.notifier)
            .save('rv_new');

        expect(saved, isFalse);
        expect(container!.read(keyStorageFailedProvider), isTrue);
      },
    );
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

    test(
      'reports a failed base URL write instead of claiming success',
      () async {
        final (
          SharedPreferences prefs,
          _ControllablePrefsStore store,
        ) = await _prefsWithFailures(<String, Object>{});
        store.failWrites = true;
        container = _containerWith(prefs);

        final BaseUrlSaveResult result = await container!
            .read(baseUrlProvider.notifier)
            .save('https://api.river.ai/v2');

        expect(result.saved, isFalse);
        expect(result.persistenceFailed, isTrue);
        expect(container!.read(baseUrlProvider), 'https://api.river.ai/v2');

        final SharedPreferences restarted = await _restartPreferences();
        expect(
          restarted.getString(BaseUrlNotifier.storageKey),
          isNull,
          reason: 'the failed write must not be presented as persisted',
        );
      },
    );

    test('reports a failed reset instead of claiming success', () async {
      final (
        SharedPreferences prefs,
        _ControllablePrefsStore store,
      ) = await _prefsWithFailures(<String, Object>{
        BaseUrlNotifier.storageKey: 'https://proxy.example/v1',
      });
      store.failRemovals = true;
      container = _containerWith(prefs);

      final BaseUrlSaveResult result = await container!
          .read(baseUrlProvider.notifier)
          .save('', confirmOriginChange: true);

      expect(result.saved, isFalse);
      expect(result.persistenceFailed, isTrue);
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

      final bool persisted = await container!
          .read(selectedModelProvider.notifier)
          .select('zai-org/GLM-5.3-Flash');

      expect(persisted, isTrue);
      expect(container!.read(selectedModelProvider), 'zai-org/GLM-5.3-Flash');

      final ProviderContainer second = _containerWith(prefs);
      addTearDown(second.dispose);
      expect(
        second.read(selectedModelProvider),
        'zai-org/GLM-5.3-Flash',
        reason: 'the chosen model must survive a restart',
      );
    });

    test('select reports a failed write instead of claiming success', () async {
      final (
        SharedPreferences prefs,
        _ControllablePrefsStore store,
      ) = await _prefsWithFailures(<String, Object>{});
      store.failWrites = true;
      container = _containerWith(prefs);

      final bool persisted = await container!
          .read(selectedModelProvider.notifier)
          .select('zai-org/GLM-5.3-Flash');

      expect(persisted, isFalse);
      expect(
        container!.read(selectedModelProvider),
        'zai-org/GLM-5.3-Flash',
        reason: 'the session still uses the model the user tapped',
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

  group('effectiveModelProvider', () {
    test('uses the saved model while discovery is still loading', () async {
      final SharedPreferences prefs = await _prefsWith(<String, Object>{});
      final Completer<List<AiModel>> gate = Completer<List<AiModel>>();
      final FakeAiGateway gateway = FakeAiGateway(
        models: const <AiModel>[AiModel(id: 'only/model')],
        modelsGate: gate,
      );
      container = _containerWith(prefs, gateway: gateway);
      await container!
          .read(selectedModelProvider.notifier)
          .select('saved/model');

      expect(container!.read(effectiveModelProvider), 'saved/model');

      final Future<List<AiModel>> loading = container!.read(
        aiModelsProvider.future,
      );
      gate.complete(const <AiModel>[AiModel(id: 'only/model')]);
      await loading;
    });

    test('uses the saved model when discovery failed', () async {
      final SharedPreferences prefs = await _prefsWith(<String, Object>{});
      final FakeAiGateway gateway = FakeAiGateway(
        error: const AiErrorException(
          AiError(AiErrorKind.network, message: 'offline'),
        ),
      );
      container = _containerWith(prefs, gateway: gateway);
      await container!
          .read(selectedModelProvider.notifier)
          .select('saved/model');

      try {
        await container!.read(aiModelsProvider.future);
      } on AiErrorException {
        // Expected: the list could not be fetched.
      }

      expect(container!.read(effectiveModelProvider), 'saved/model');
    });

    test('replaces a stale saved id once the model list arrives', () async {
      final SharedPreferences prefs = await _prefsWith(<String, Object>{});
      final FakeAiGateway gateway = FakeAiGateway(
        models: const <AiModel>[AiModel(id: 'only/model')],
      );
      container = _containerWith(prefs, gateway: gateway);
      await container!
          .read(selectedModelProvider.notifier)
          .select('retired/model');

      await container!.read(aiModelsProvider.future);

      expect(
        container!.read(effectiveModelProvider),
        'only/model',
        reason: 'the picker and the request must not submit a retired id',
      );
    });

    test('prefers the default model over the first served model', () async {
      final SharedPreferences prefs = await _prefsWith(<String, Object>{});
      final FakeAiGateway gateway = FakeAiGateway(
        models: const <AiModel>[
          AiModel(id: 'other/model'),
          AiModel(id: AiModel.defaultId),
        ],
      );
      container = _containerWith(prefs, gateway: gateway);
      await container!
          .read(selectedModelProvider.notifier)
          .select('retired/model');

      await container!.read(aiModelsProvider.future);

      expect(container!.read(effectiveModelProvider), AiModel.defaultId);
    });
  });

  group('aiModelsProvider', () {
    test('resolves the models through the AiGateway', () async {
      final SharedPreferences prefs = await _prefsWith(<String, Object>{});
      final FakeAiGateway gateway = FakeAiGateway(
        models: const <AiModel>[AiModel(id: 'fake/model')],
      );
      container = _containerWith(prefs, gateway: gateway);

      final List<AiModel> models = await container!.read(
        aiModelsProvider.future,
      );

      expect(models, hasLength(1));
      expect(models.single.id, 'fake/model');
      expect(gateway.listModelsCalls, 1);
    });

    test('refetches when the api key changes', () async {
      final SharedPreferences prefs = await _prefsWith(<String, Object>{});
      final GatewayCallCounter counter = GatewayCallCounter();
      const List<AiModel> served = <AiModel>[AiModel(id: 'fake/model')];
      final ProviderContainer local = ProviderContainer(
        overrides: <Override>[
          sharedPreferencesProvider.overrideWithValue(prefs),
          keyStoreProvider.overrideWithValue(MemoryKeyStore()),
          keyPreferencesProvider.overrideWithValue(KeyPreferences(prefs)),
          aiGatewayProvider.overrideWith((ref) {
            ref.watch(apiConfigProvider);
            return FakeAiGateway(counter: counter, models: served);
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

/// A key store whose delete silently cannot be confirmed.
class _StickyKeyStore extends MemoryKeyStore {
  _StickyKeyStore(super.value);

  @override
  Future<bool> delete() async => false;
}

/// A key store that claims a successful write without persisting it.
class _UnpersistedKeyStore extends MemoryKeyStore {
  @override
  Future<bool> write(String value) async => true;
}

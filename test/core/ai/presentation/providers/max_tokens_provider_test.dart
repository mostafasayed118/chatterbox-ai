import 'package:chat_ai_app/core/ai/domain/ai_service.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/max_tokens_provider.dart';
import 'package:chat_ai_app/core/presentation/providers/storage_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<SharedPreferences> prefsWith(Map<String, Object> values) async {
    SharedPreferences.setMockInitialValues(values);
    return SharedPreferences.getInstance();
  }

  ProviderContainer containerFor(SharedPreferences prefs) {
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);
    return container;
  }

  test('the allowed set and default are the documented values', () {
    expect(MaxTokensNotifier.allowedValues, <int>[512, 1024, 2048, 4096]);
    expect(AiDefaults.maxTokens, 1024);
  });

  test('the budget defaults to AiDefaults.maxTokens when unset', () async {
    final SharedPreferences prefs = await prefsWith(<String, Object>{});
    final ProviderContainer container = containerFor(prefs);

    expect(container.read(maxTokensProvider), AiDefaults.maxTokens);
  });

  for (final int value in <int>[512, 1024, 2048, 4096]) {
    test('a stored $value is restored', () async {
      final SharedPreferences prefs = await prefsWith(<String, Object>{
        MaxTokensNotifier.storageKey: value,
      });
      final ProviderContainer container = containerFor(prefs);

      expect(container.read(maxTokensProvider), value);
    });
  }

  test('every allowed selection persists across provider reloads', () async {
    final SharedPreferences prefs = await prefsWith(<String, Object>{});
    final ProviderContainer container = containerFor(prefs);

    for (final int value in <int>[512, 1024, 2048, 4096]) {
      expect(
        await container.read(maxTokensProvider.notifier).select(value),
        isTrue,
      );
      expect(container.read(maxTokensProvider), value);
      expect(prefs.getInt(MaxTokensNotifier.storageKey), value);
      expect(containerFor(prefs).read(maxTokensProvider), value);
    }
  });

  test('an unknown stored budget falls back to the default', () async {
    for (final Object stored in <Object>[
      999,
      0,
      -1024,
      65,
      8192,
      '2048',
      1024.0,
      true,
    ]) {
      final SharedPreferences prefs = await prefsWith(<String, Object>{
        MaxTokensNotifier.storageKey: stored,
      });

      expect(
        containerFor(prefs).read(maxTokensProvider),
        AiDefaults.maxTokens,
        reason: 'stored $stored must not reach a request',
      );
    }
  });

  test('select refuses a value outside the allowed set', () async {
    final SharedPreferences prefs = await prefsWith(<String, Object>{});
    final ProviderContainer container = containerFor(prefs);

    expect(
      await container.read(maxTokensProvider.notifier).select(1500),
      isFalse,
    );

    expect(container.read(maxTokensProvider), AiDefaults.maxTokens);
    expect(prefs.get(MaxTokensNotifier.storageKey), isNull);
  });

  test('a refused write rolls back to the committed budget', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final _RefusingPrefsStore store = _RefusingPrefsStore();
    SharedPreferencesStorePlatform.instance = store;
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setInt(MaxTokensNotifier.storageKey, 2048);
    final ProviderContainer container = containerFor(prefs);
    expect(container.read(maxTokensProvider), 2048);

    store.refuse = true;
    expect(
      await container.read(maxTokensProvider.notifier).select(4096),
      isFalse,
    );

    expect(
      container.read(maxTokensProvider),
      2048,
      reason: 'a failed write must not be presented as saved',
    );
    // SharedPreferences updates its in-memory cache even when the platform
    // write is refused, so the durable value is not asserted here.
  });
}

/// A preference store whose writes can be refused on demand.
class _RefusingPrefsStore extends InMemorySharedPreferencesStore {
  _RefusingPrefsStore() : super.withData(<String, Object>{});

  bool refuse = false;

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (refuse) return false;
    return super.setValue(valueType, key, value);
  }
}

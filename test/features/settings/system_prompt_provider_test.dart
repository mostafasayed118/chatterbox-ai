import 'package:chat_ai_app/core/ai/system_prompt_provider.dart';
import 'package:chat_ai_app/core/storage/storage_providers.dart';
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

  test('save persists the trimmed prompt across provider reloads', () async {
    final SharedPreferences prefs = await prefsWith(<String, Object>{});
    final ProviderContainer first = containerFor(prefs);

    expect(
      await first.read(systemPromptProvider.notifier).save('  Be concise.  '),
      isTrue,
    );
    expect(first.read(systemPromptProvider), 'Be concise.');
    expect(prefs.getString(SystemPromptNotifier.storageKey), 'Be concise.');

    final ProviderContainer second = containerFor(prefs);
    expect(second.read(systemPromptProvider), 'Be concise.');
  });

  test('an all-whitespace save is stored as unset', () async {
    final SharedPreferences prefs = await prefsWith(<String, Object>{
      SystemPromptNotifier.storageKey: 'old prompt',
    });
    final ProviderContainer container = containerFor(prefs);
    expect(container.read(systemPromptProvider), 'old prompt');

    expect(
      await container.read(systemPromptProvider.notifier).save('   \n\t '),
      isTrue,
    );

    expect(container.read(systemPromptProvider), isEmpty);
    expect(prefs.getString(SystemPromptNotifier.storageKey), isNull);
    expect(containerFor(prefs).read(systemPromptProvider), isEmpty);
  });

  test('clear removes the stored prompt', () async {
    final SharedPreferences prefs = await prefsWith(<String, Object>{
      SystemPromptNotifier.storageKey: 'Be nice.',
    });
    final ProviderContainer container = containerFor(prefs);

    expect(await container.read(systemPromptProvider.notifier).clear(), isTrue);

    expect(container.read(systemPromptProvider), isEmpty);
    expect(prefs.getString(SystemPromptNotifier.storageKey), isNull);
  });

  test('a refused write rolls back to the stored prompt', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final _RefusingPrefsStore store = _RefusingPrefsStore();
    SharedPreferencesStorePlatform.instance = store;
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(SystemPromptNotifier.storageKey, 'stored prompt');
    final ProviderContainer container = containerFor(prefs);
    expect(container.read(systemPromptProvider), 'stored prompt');

    store.refuse = true;
    expect(
      await container.read(systemPromptProvider.notifier).save('new prompt'),
      isFalse,
    );

    expect(
      container.read(systemPromptProvider),
      'stored prompt',
      reason: 'a failed write must not be presented as saved',
    );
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

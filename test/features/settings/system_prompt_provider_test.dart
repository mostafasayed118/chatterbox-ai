import 'package:chat_ai_app/core/ai/presentation/providers/system_prompt_provider.dart';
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

  test('save clamps the prompt to the 4,000 character cap', () async {
    final SharedPreferences prefs = await prefsWith(<String, Object>{});
    final ProviderContainer container = containerFor(prefs);
    final String oversized = 'x' * (SystemPromptNotifier.maxChars + 500);

    expect(
      await container.read(systemPromptProvider.notifier).save(oversized),
      isTrue,
    );

    expect(
      container.read(systemPromptProvider).length,
      SystemPromptNotifier.maxChars,
    );
    expect(
      prefs.getString(SystemPromptNotifier.storageKey)!.length,
      SystemPromptNotifier.maxChars,
    );
  });

  test('build clamps a stored prompt that exceeds the cap', () async {
    final SharedPreferences prefs = await prefsWith(<String, Object>{
      SystemPromptNotifier.storageKey:
          'y' * (SystemPromptNotifier.maxChars + 1),
    });

    expect(
      containerFor(prefs).read(systemPromptProvider).length,
      SystemPromptNotifier.maxChars,
    );
  });

  test('clamping never splits a surrogate pair', () async {
    final SharedPreferences prefs = await prefsWith(<String, Object>{});
    final ProviderContainer container = containerFor(prefs);
    final String emoji = String.fromCharCode(0x1F600);
    final String prompt =
        '${'a' * (SystemPromptNotifier.maxChars - 1)}$emoji tail';

    expect(
      await container.read(systemPromptProvider.notifier).save(prompt),
      isTrue,
    );

    final String saved = container.read(systemPromptProvider);
    expect(saved.length, SystemPromptNotifier.maxChars - 1);
    final int last = saved.codeUnitAt(saved.length - 1);
    expect(
      last >= 0xD800 && last <= 0xDBFF,
      isFalse,
      reason: 'a lone high surrogate would corrupt the request body',
    );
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

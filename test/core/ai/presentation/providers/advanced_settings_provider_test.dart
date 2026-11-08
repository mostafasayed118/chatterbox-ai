import 'package:chat_ai_app/core/ai/domain/advanced_settings.dart';
import 'package:chat_ai_app/core/ai/domain/context_budget.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/advanced_settings_provider.dart';
import 'package:chat_ai_app/core/storage/domain/settings_repository.dart';
import 'package:chat_ai_app/core/storage/presentation/providers/settings_repository_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeSettingsRepository implements SettingsRepository {
  _FakeSettingsRepository([Map<String, Object?>? values])
    : values = values ?? <String, Object?>{};

  final Map<String, Object?> values;
  bool failWrites = false;

  @override
  Future<Map<String, Object?>> loadAll() async => Map.of(values);

  @override
  Future<void> put(String key, Object? value) async {
    if (failWrites) throw StateError('write failed');
    values[key] = value;
  }

  @override
  Future<void> putAll(Map<String, Object?> batch) async {
    for (final entry in batch.entries) {
      await put(entry.key, entry.value);
    }
  }

  @override
  Future<void> remove(String key) async {
    values.remove(key);
  }

  @override
  Future<void> clear() async {
    values.clear();
  }
}

ProviderContainer _container(_FakeSettingsRepository repository) {
  final container = ProviderContainer(
    overrides: <Override>[
      settingsRepositoryProvider.overrideWithValue(repository),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  test('an empty repository returns the defaults', () async {
    final container = _container(_FakeSettingsRepository());
    final settings = await container.read(advancedSettingsProvider.future);
    expect(settings, isA<AdvancedSettings>());
    expect(settings.maxTokens, 4096);
    expect(settings.contextBudgetTokens, 100000);
  });

  test('saving persists and a new container reloads it', () async {
    final repository = _FakeSettingsRepository();
    final container = _container(repository);
    await container.read(advancedSettingsProvider.future);

    final saved = await container
        .read(advancedSettingsProvider.notifier)
        .save(
          const AdvancedSettings(
            maxTokens: 8192,
            contextPolicy: ContextPolicy.full,
            requestTimeoutSeconds: 600,
            retryAttempts: 5,
          ),
        );
    expect(saved, isTrue);

    final reloaded = _container(repository);
    final settings = await reloaded.read(advancedSettingsProvider.future);
    expect(settings.maxTokens, 8192);
    expect(settings.contextPolicy, ContextPolicy.full);
    expect(settings.requestTimeoutSeconds, 600);
    expect(settings.retryAttempts, 5);
  });

  test('invalid stored json falls back to defaults', () async {
    final repository = _FakeSettingsRepository(<String, Object?>{
      AdvancedSettingsNotifier.storageKey: 'not a map',
    });
    final container = _container(repository);
    final settings = await container.read(advancedSettingsProvider.future);
    expect(settings.maxTokens, 4096);
  });

  test('a failed write leaves the previous value in place', () async {
    final repository = _FakeSettingsRepository();
    final container = _container(repository);
    await container.read(advancedSettingsProvider.future);
    repository.failWrites = true;

    final saved = await container
        .read(advancedSettingsProvider.notifier)
        .save(const AdvancedSettings(maxTokens: 8192));

    expect(saved, isFalse);
    expect(container.read(advancedSettingsProvider).value!.maxTokens, 4096);
  });
}

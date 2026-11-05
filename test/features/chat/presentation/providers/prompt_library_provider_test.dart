import 'package:chat_ai_app/core/presentation/providers/storage_providers.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/prompt_library_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<SharedPreferences> _prefs([
  Map<String, Object> values = const {},
]) async {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

ProviderContainer _container(SharedPreferences prefs) {
  final container = ProviderContainer(
    overrides: <Override>[sharedPreferencesProvider.overrideWithValue(prefs)],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  test('a saved prompt survives a rebuild', () async {
    final prefs = await _prefs();
    final container = _container(prefs);

    final saved = await container
        .read(promptLibraryProvider.notifier)
        .save(title: 'Summarise', body: 'Summarise this:');

    expect(saved, isTrue);
    expect(container.read(promptLibraryProvider), hasLength(1));

    final rebuilt = _container(prefs);
    expect(rebuilt.read(promptLibraryProvider).single.title, 'Summarise');
  });

  test('removing a prompt persists the removal', () async {
    final prefs = await _prefs();
    final container = _container(prefs);
    await container
        .read(promptLibraryProvider.notifier)
        .save(title: 'Keep', body: 'body');
    final id = container.read(promptLibraryProvider).single.id;

    final removed = await container
        .read(promptLibraryProvider.notifier)
        .remove(id);

    expect(removed, isTrue);
    expect(container.read(promptLibraryProvider), isEmpty);

    final rebuilt = _container(prefs);
    expect(rebuilt.read(promptLibraryProvider), isEmpty);
  });

  test('an empty title or body is refused', () async {
    final container = _container(await _prefs());

    expect(
      await container
          .read(promptLibraryProvider.notifier)
          .save(title: '  ', body: 'body'),
      isFalse,
    );
    expect(
      await container
          .read(promptLibraryProvider.notifier)
          .save(title: 'title', body: ' '),
      isFalse,
    );
    expect(container.read(promptLibraryProvider), isEmpty);
  });
}

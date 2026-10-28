import 'dart:async';

import 'package:chat_ai_app/core/presentation/providers/storage_providers.dart';
import 'package:chat_ai_app/core/presentation/theme/theme_notifier.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

void main() {
  late ProviderContainer container;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    container = ProviderContainer(
      overrides: <Override>[sharedPreferencesProvider.overrideWithValue(prefs)],
    );
  });

  tearDown(() {
    container.dispose();
  });

  group('ThemeNotifier', () {
    test('starts in light mode', () {
      expect(container.read(themeProvider), ThemeMode.light);
    });

    test('setTheme flips light to dark and back to light', () {
      final ThemeNotifier notifier = container.read(themeProvider.notifier);

      expect(container.read(themeProvider), ThemeMode.light);

      notifier.setTheme(ThemeMode.dark);
      expect(container.read(themeProvider), ThemeMode.dark);

      notifier.setTheme(ThemeMode.light);
      expect(container.read(themeProvider), ThemeMode.light);
    });

    test('setTheme sets an explicit mode', () {
      final ThemeNotifier notifier = container.read(themeProvider.notifier);

      notifier.setTheme(ThemeMode.dark);
      expect(container.read(themeProvider), ThemeMode.dark);

      notifier.setTheme(ThemeMode.system);
      expect(container.read(themeProvider), ThemeMode.system);

      notifier.setTheme(ThemeMode.light);
      expect(container.read(themeProvider), ThemeMode.light);
    });

    test('setTheme notifies listeners of the provider', () {
      final List<ThemeMode> seen = <ThemeMode>[];
      container.listen<ThemeMode>(themeProvider, (
        ThemeMode? previous,
        ThemeMode next,
      ) {
        seen.add(next);
      });

      container.read(themeProvider.notifier).setTheme(ThemeMode.dark);

      expect(seen, <ThemeMode>[ThemeMode.dark]);
      expect(container.read(themeProvider), ThemeMode.dark);
    });
  });

  group('persistence', () {
    ProviderContainer containerWith(SharedPreferences prefs) {
      final ProviderContainer restored = ProviderContainer(
        overrides: <Override>[
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
      );
      addTearDown(restored.dispose);
      return restored;
    }

    test(
      'setTheme writes the mode and a new container reads it back',
      () async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        final SharedPreferences prefs = await SharedPreferences.getInstance();

        final ProviderContainer first = containerWith(prefs);
        await first.read(themeProvider.notifier).setTheme(ThemeMode.dark);
        expect(prefs.getString(ThemeNotifier.storageKey), 'dark');

        final ProviderContainer restored = containerWith(prefs);
        expect(restored.read(themeProvider), ThemeMode.dark);
      },
    );

    test("'system' round-trips through storage", () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        ThemeNotifier.storageKey: 'system',
      });
      final SharedPreferences prefs = await SharedPreferences.getInstance();

      final ProviderContainer restored = containerWith(prefs);
      expect(restored.read(themeProvider), ThemeMode.system);

      await restored.read(themeProvider.notifier).setTheme(ThemeMode.system);
      expect(prefs.getString(ThemeNotifier.storageKey), 'system');
    });

    test('an unknown stored value falls back to light', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        ThemeNotifier.storageKey: 'neon',
      });
      final SharedPreferences prefs = await SharedPreferences.getInstance();

      final ProviderContainer restored = containerWith(prefs);
      expect(restored.read(themeProvider), ThemeMode.light);
    });

    test('kThemeModes exposes light, dark and system', () {
      expect(kThemeModes, <ThemeMode>[
        ThemeMode.light,
        ThemeMode.dark,
        ThemeMode.system,
      ]);
    });
  });

  group('unverified writes', () {
    Future<(ProviderContainer, _FailingPreferencesStore)>
    failingContainer() async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final store = _FailingPreferencesStore();
      SharedPreferencesStorePlatform.instance = store;
      addTearDown(
        () => SharedPreferences.setMockInitialValues(<String, Object>{}),
      );
      final prefs = await SharedPreferences.getInstance();
      final ProviderContainer failing = ProviderContainer(
        overrides: <Override>[
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
      );
      addTearDown(failing.dispose);
      return (failing, store);
    }

    test(
      'setTheme returns false and reverts when the write is refused',
      () async {
        final (ProviderContainer failing, _) = await failingContainer();

        final bool saved = await failing
            .read(themeProvider.notifier)
            .setTheme(ThemeMode.dark);

        expect(saved, isFalse);
        expect(failing.read(themeProvider), ThemeMode.light);
      },
    );

    test('setTheme restores the previous explicit mode on failure', () async {
      final (ProviderContainer failing, _FailingPreferencesStore store) =
          await failingContainer();
      store.failWrites = false;
      final notifier = failing.read(themeProvider.notifier);
      expect(await notifier.setTheme(ThemeMode.system), isTrue);
      expect(failing.read(themeProvider), ThemeMode.system);

      store.failWrites = true;
      final bool saved = await notifier.setTheme(ThemeMode.dark);

      expect(saved, isFalse);
      expect(failing.read(themeProvider), ThemeMode.system);
    });

    test(
      'setTheme returns false instead of throwing when the write throws',
      () async {
        final (ProviderContainer failing, _FailingPreferencesStore store) =
            await failingContainer();
        store.throwOnWrite = true;

        final bool saved = await failing
            .read(themeProvider.notifier)
            .setTheme(ThemeMode.dark);

        expect(saved, isFalse);
        expect(failing.read(themeProvider), ThemeMode.light);
      },
    );

    test('a failed older write does not revert a newer selection', () async {
      final (ProviderContainer failing, _FailingPreferencesStore store) =
          await failingContainer();
      store.failWrites = false;
      final notifier = failing.read(themeProvider.notifier);
      store.delayGate = Completer<void>();
      store.delayedValue = 'dark';

      final Future<bool> older = notifier.setTheme(ThemeMode.dark);
      await pumpEventQueue();
      final Future<bool> newer = notifier.setTheme(ThemeMode.system);
      expect(failing.read(themeProvider), ThemeMode.system);

      store.delayGate!.complete();
      expect(await older, isFalse);
      expect(await newer, isTrue);
      expect(
        failing.read(themeProvider),
        ThemeMode.system,
        reason: 'a failed older write must not clobber the newer selection',
      );
      expect(
        failing
            .read(sharedPreferencesProvider)
            .getString(ThemeNotifier.storageKey),
        'system',
      );
    });

    test('a newer failed write settles on the older successful one', () async {
      final (ProviderContainer failing, _FailingPreferencesStore store) =
          await failingContainer();
      store.failWrites = false;
      final notifier = failing.read(themeProvider.notifier);
      store.delayGate = Completer<void>();
      store.delayedValue = 'dark';
      store.delayedResult = true;

      final Future<bool> older = notifier.setTheme(ThemeMode.dark);
      await pumpEventQueue();
      // The newer selection fails while the older write is still in flight.
      store.failWrites = true;
      final Future<bool> newer = notifier.setTheme(ThemeMode.system);
      store.delayGate!.complete();

      expect(await older, isTrue);
      expect(await newer, isFalse);
      expect(
        failing.read(themeProvider),
        ThemeMode.dark,
        reason: 'state must match the value the disk actually holds',
      );
      expect(
        store.durable(ThemeNotifier.storageKey),
        'dark',
        reason: 'the durable store must hold the value state settled on',
      );
    });

    test('setTheme returns true when the write is persisted', () async {
      final bool saved = await container
          .read(themeProvider.notifier)
          .setTheme(ThemeMode.dark);

      expect(saved, isTrue);
      expect(container.read(themeProvider), ThemeMode.dark);
    });
  });
}

class _FailingPreferencesStore extends SharedPreferencesStorePlatform {
  bool failWrites = true;
  bool throwOnWrite = false;

  /// A write for this value waits for [delayGate] and then fails, so a test
  /// can let a newer write land first.
  Object? delayedValue;
  Completer<void>? delayGate;

  /// Whether the delayed write succeeds once [delayGate] opens.
  bool delayedResult = false;
  final Map<String, Object> _data = <String, Object>{};

  /// The durable value for [key], accounting for the plugin's prefix.
  Object? durable(String key) => _data['flutter.$key'];

  @override
  Future<bool> clear() async => true;

  @override
  Future<Map<String, Object>> getAll() async => Map<String, Object>.of(_data);

  @override
  Future<bool> remove(String key) async {
    if (throwOnWrite) throw StateError('remove failed');
    if (failWrites) return false;
    _data.remove(key);
    return true;
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (throwOnWrite) throw StateError('set failed');
    if (value == delayedValue) {
      await delayGate!.future;
      if (!delayedResult) return false;
      _data[key] = value;
      return true;
    }
    if (failWrites) return false;
    _data[key] = value;
    return true;
  }
}

import 'package:chat_ai_app/core/storage/storage_providers.dart';
import 'package:chat_ai_app/core/theme/theme_notifier.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
        first.read(themeProvider.notifier).setTheme(ThemeMode.dark);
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

      restored.read(themeProvider.notifier).setTheme(ThemeMode.system);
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
}

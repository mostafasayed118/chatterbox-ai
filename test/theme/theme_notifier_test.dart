import 'package:chat_ai_app/core/theme/theme_notifier.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late ProviderContainer container;

  setUp(() {
    container = ProviderContainer();
  });

  tearDown(() {
    container.dispose();
  });

  group('ThemeNotifier', () {
    test('starts in light mode', () {
      expect(container.read(themeProvider), ThemeMode.light);
    });

    test('toggleTheme flips light to dark and back to light', () {
      final ThemeNotifier notifier = container.read(themeProvider.notifier);

      expect(container.read(themeProvider), ThemeMode.light);

      notifier.toggleTheme();
      expect(container.read(themeProvider), ThemeMode.dark);

      notifier.toggleTheme();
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

    test('the notifier is bound to the provider state', () {
      final ThemeNotifier notifier = container.read(themeProvider.notifier);

      notifier.toggleTheme();

      expect(notifier.state, ThemeMode.dark);
      expect(container.read(themeProvider), ThemeMode.dark);
    });
  });
}

import 'package:chat_ai_app/core/ai/ai_providers.dart';
import 'package:chat_ai_app/core/theme/theme_notifier.dart';
import 'package:chat_ai_app/core/utils/app_strings.dart';
import 'package:chat_ai_app/features/settings/screens/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String _apiKeyStorageKey = 'ai.api_key';

void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    prefs = await SharedPreferences.getInstance();
  });

  Future<ProviderContainer> pumpSettings(WidgetTester tester) async {
    // A tall surface so the whole form, including the security note at the
    // bottom of the list, is laid out and built.
    tester.view.physicalSize = const Size(1000, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: SettingsScreen()),
      ),
    );
    return container;
  }

  /// Lets the save snack bar time out so no timer is left pending.
  Future<void> drainSnackBar(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 1));
  }

  group('SettingsScreen', () {
    testWidgets('saving the key updates the provider and persists it', (
      tester,
    ) async {
      final ProviderContainer container = await pumpSettings(tester);

      await tester.enterText(find.byType(TextField).first, 'rv_secret');
      await tester.pump();
      await tester.tap(find.text(AppStrings.settingsSave));
      await tester.pump();

      expect(container.read(apiKeyProvider), 'rv_secret');
      expect(prefs.getString(_apiKeyStorageKey), 'rv_secret');

      await drainSnackBar(tester);
    });

    testWidgets('the remove key button clears the stored key', (tester) async {
      final ProviderContainer container = await pumpSettings(tester);

      await tester.enterText(find.byType(TextField).first, 'rv_secret');
      await tester.pump();
      await tester.tap(find.text(AppStrings.settingsSave));
      await tester.pump();
      expect(prefs.getString(_apiKeyStorageKey), 'rv_secret');

      await tester.tap(find.text(AppStrings.settingsClearKey));
      await tester.pump();

      expect(prefs.getString(_apiKeyStorageKey), isNull);
      expect(container.read(apiKeyProvider), isEmpty);

      await drainSnackBar(tester);
    });

    testWidgets('the theme segmented button sets the theme', (tester) async {
      final ProviderContainer container = await pumpSettings(tester);

      expect(container.read(themeProvider), ThemeMode.light);

      await tester.tap(find.text(AppStrings.settingsThemeDark));
      await tester.pump();
      expect(container.read(themeProvider), ThemeMode.dark);

      await tester.tap(find.text(AppStrings.settingsThemeLight));
      await tester.pump();
      expect(container.read(themeProvider), ThemeMode.light);
    });

    testWidgets('shows the security note', (tester) async {
      await pumpSettings(tester);

      expect(find.text(AppStrings.settingsSecurityNote), findsOneWidget);
    });
  });
}

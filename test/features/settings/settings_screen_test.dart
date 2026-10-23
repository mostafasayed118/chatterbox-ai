import 'package:chat_ai_app/core/ai/ai_providers.dart';
import 'package:chat_ai_app/core/storage/key_store.dart';
import 'package:chat_ai_app/core/theme/theme_notifier.dart';
import 'package:chat_ai_app/features/notifications/platform_notifications.dart';
import 'package:chat_ai_app/features/settings/screens/settings_screen.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/notifications/fake_notification_platform.dart';
import '../../helpers/l10n.dart';

void main() {
  late SharedPreferences prefs;
  late MemoryKeyStore keyStore;
  late FakeNotificationPlatform platform;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    prefs = await SharedPreferences.getInstance();
    keyStore = MemoryKeyStore();
    platform = FakeNotificationPlatform();
  });

  Future<ProviderContainer> pumpSettings(WidgetTester tester) async {
    // A tall surface so the whole form, including the security note at the
    // bottom of the list, is laid out and built.
    tester.view.physicalSize = const Size(1000, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        sharedPreferencesProvider.overrideWithValue(prefs),
        keyStoreProvider.overrideWithValue(keyStore),
        notificationPlatformProvider.overrideWithValue(platform),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: SettingsScreen(),
        ),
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
    testWidgets('saving the key updates the provider and the key store', (
      tester,
    ) async {
      final ProviderContainer container = await pumpSettings(tester);

      await tester.enterText(find.byType(TextField).first, 'rv_secret');
      await tester.pump();
      await tester.tap(find.text(enL10n.settingsSave));
      await tester.pump();

      expect(container.read(apiKeyProvider), 'rv_secret');
      expect(keyStore.value, 'rv_secret');
      expect(
        prefs.getString('ai.api_key'),
        isNull,
        reason: 'the key must never be written to plaintext preferences',
      );

      await drainSnackBar(tester);
    });

    testWidgets('the remove key button clears the stored key', (tester) async {
      final ProviderContainer container = await pumpSettings(tester);

      await tester.enterText(find.byType(TextField).first, 'rv_secret');
      await tester.pump();
      await tester.tap(find.text(enL10n.settingsSave));
      await tester.pump();
      expect(keyStore.value, 'rv_secret');

      await tester.tap(find.text(enL10n.settingsClearKey));
      await tester.pump();

      expect(keyStore.value, isNull);
      expect(container.read(apiKeyProvider), isEmpty);

      await drainSnackBar(tester);
    });

    testWidgets('the theme segmented button sets the theme', (tester) async {
      final ProviderContainer container = await pumpSettings(tester);

      expect(container.read(themeProvider), ThemeMode.light);

      await tester.tap(find.text(enL10n.settingsThemeDark));
      await tester.pump();
      expect(container.read(themeProvider), ThemeMode.dark);

      await tester.tap(find.text(enL10n.settingsThemeLight));
      await tester.pump();
      expect(container.read(themeProvider), ThemeMode.light);
    });

    testWidgets('shows the security note', (tester) async {
      await pumpSettings(tester);

      expect(find.text(enL10n.settingsSecurityNote), findsOneWidget);
    });

    testWidgets('enabling the reminder schedules the localized copy', (
      tester,
    ) async {
      final AppLocalizationsEn en = AppLocalizationsEn();
      await pumpSettings(tester);

      await tester.ensureVisible(find.byType(SwitchListTile));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();

      expect(platform.scheduled.single.title, en.reminderNotificationTitle);
      expect(platform.scheduled.single.body, en.reminderNotificationBody);
      expect(platform.initialisedChannelName, en.reminderToggle);
    });
  });
}

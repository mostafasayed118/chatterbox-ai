import 'package:chat_ai_app/core/ai/ai_providers.dart';
import 'package:chat_ai_app/features/notifications/platform_notifications.dart';
import 'package:chat_ai_app/features/notifications/reminder_settings.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_notification_platform.dart';

void main() {
  late SharedPreferences prefs;
  late FakeNotificationPlatform platform;
  late AppLocalizations l10n;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    prefs = await SharedPreferences.getInstance();
    platform = FakeNotificationPlatform();
    l10n = await AppLocalizations.delegate.load(const Locale('en'));
  });

  Future<void> pumpTile(WidgetTester tester) {
    return tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          sharedPreferencesProvider.overrideWithValue(prefs),
          notificationPlatformProvider.overrideWithValue(platform),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: ReminderSettingsTile()),
        ),
      ),
    );
  }

  group('ReminderSettingsTile', () {
    testWidgets('renders the reminder toggle', (WidgetTester tester) async {
      await pumpTile(tester);

      expect(find.text(l10n.reminderToggle), findsOneWidget);
      expect(find.text(l10n.reminderDescription), findsOneWidget);
      expect(find.byType(SwitchListTile), findsOneWidget);
    });

    testWidgets('toggling on enables and schedules the reminder', (
      WidgetTester tester,
    ) async {
      await pumpTile(tester);

      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();

      expect(platform.permissionRequests, 1);
      expect(platform.scheduled, hasLength(1));
      expect(prefs.getBool('notifications.reminder_enabled'), isTrue);
      final SwitchListTile tile = tester.widget<SwitchListTile>(
        find.byType(SwitchListTile),
      );
      expect(tile.value, isTrue);
      expect(find.text(l10n.reminderTime), findsOneWidget);
    });

    testWidgets('a denied permission shows the explanation', (
      WidgetTester tester,
    ) async {
      platform = FakeNotificationPlatform(permissionResult: false);
      await pumpTile(tester);

      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();

      expect(find.text(l10n.notificationPermissionDenied), findsOneWidget);
      final SwitchListTile tile = tester.widget<SwitchListTile>(
        find.byType(SwitchListTile),
      );
      expect(tile.value, isFalse);
    });
  });
}

import 'dart:ui' show Tristate;

import 'package:chat_ai_app/core/presentation/providers/storage_providers.dart';
import 'package:chat_ai_app/features/notifications/data/prefs_reminder_store.dart';
import 'package:chat_ai_app/features/notifications/domain/ports/reminder_store.dart';
import 'package:chat_ai_app/features/notifications/presentation/providers/notification_providers.dart';
import 'package:chat_ai_app/features/notifications/presentation/widgets/reminder_settings_tile.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations_ar.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../helpers/fake_notification_platform.dart';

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

  Future<void> pumpTile(WidgetTester tester, {Locale? locale}) {
    return tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          sharedPreferencesProvider.overrideWithValue(prefs),
          notificationPlatformProvider.overrideWithValue(platform),
          reminderStoreProvider.overrideWith(
            (ref) => PrefsReminderStore(ref.watch(sharedPreferencesProvider)),
          ),
        ],
        child: MaterialApp(
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(body: ReminderSettingsTile()),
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
      expect(prefs.getBool(ReminderStore.enabledKey), isTrue);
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

    testWidgets('an unsupported platform explains and disables the toggle', (
      WidgetTester tester,
    ) async {
      platform = FakeNotificationPlatform(supported: false);
      await pumpTile(tester);

      expect(find.text(l10n.notificationsUnsupported), findsOneWidget);
      expect(find.text(l10n.notificationPermissionDenied), findsNothing);
      final SwitchListTile tile = tester.widget<SwitchListTile>(
        find.byType(SwitchListTile),
      );
      expect(tile.value, isFalse);
      expect(tile.onChanged, isNull);
    });

    testWidgets(
      'a persisted enabled state is not shown as on when unsupported',
      (WidgetTester tester) async {
        SharedPreferences.setMockInitialValues(<String, Object>{
          ReminderStore.enabledKey: true,
          ReminderStore.hourKey: 8,
          ReminderStore.minuteKey: 30,
        });
        prefs = await SharedPreferences.getInstance();
        platform = FakeNotificationPlatform(supported: false);

        await pumpTile(tester);
        await tester.pumpAndSettle();

        expect(find.text(l10n.notificationsUnsupported), findsOneWidget);
        expect(find.text(l10n.reminderTime), findsNothing);
        final SwitchListTile tile = tester.widget<SwitchListTile>(
          find.byType(SwitchListTile),
        );
        expect(tile.value, isFalse);
        expect(prefs.getBool(ReminderStore.enabledKey), isFalse);
      },
    );

    testWidgets('opening settings restores a missing OS alarm', (
      WidgetTester tester,
    ) async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        ReminderStore.enabledKey: true,
        ReminderStore.hourKey: 8,
        ReminderStore.minuteKey: 30,
        ReminderStore.languageKey: 'en',
      });
      prefs = await SharedPreferences.getInstance();
      platform = FakeNotificationPlatform();

      await pumpTile(tester);
      await tester.pumpAndSettle();

      expect(platform.scheduled, hasLength(1));
      expect(platform.scheduled.single.hour, 8);
      expect(platform.scheduled.single.minute, 30);
      expect(platform.initialisedChannelName, l10n.reminderToggle);
      expect(platform.initCalls, 1);
      expect(prefs.getBool(ReminderStore.enabledKey), isTrue);
      final SwitchListTile tile = tester.widget<SwitchListTile>(
        find.byType(SwitchListTile),
      );
      expect(tile.value, isTrue);
    });

    testWidgets(
      'opening settings turns off a reminder whose permission was revoked',
      (WidgetTester tester) async {
        SharedPreferences.setMockInitialValues(<String, Object>{
          ReminderStore.enabledKey: true,
          ReminderStore.hourKey: 8,
          ReminderStore.minuteKey: 30,
          ReminderStore.languageKey: 'en',
        });
        prefs = await SharedPreferences.getInstance();
        platform = FakeNotificationPlatform(
          permissionGranted: false,
          reminderScheduledOnOs: true,
        );

        await pumpTile(tester);
        await tester.pumpAndSettle();

        expect(find.text(l10n.notificationPermissionDenied), findsOneWidget);
        final SwitchListTile tile = tester.widget<SwitchListTile>(
          find.byType(SwitchListTile),
        );
        expect(tile.value, isFalse);
        expect(prefs.getBool(ReminderStore.enabledKey), isFalse);
      },
    );

    testWidgets('a scheduling failure shows the update failure message', (
      WidgetTester tester,
    ) async {
      platform = FakeNotificationPlatform(failScheduling: true);
      await pumpTile(tester);

      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();

      expect(find.text(l10n.reminderUpdateFailed), findsOneWidget);
      final SwitchListTile tile = tester.widget<SwitchListTile>(
        find.byType(SwitchListTile),
      );
      expect(tile.value, isFalse);
    });

    testWidgets('a failed cancel keeps the toggle on and shows the failure', (
      WidgetTester tester,
    ) async {
      await pumpTile(tester);
      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();
      expect(prefs.getBool(ReminderStore.enabledKey), isTrue);

      platform.cancelResult = false;
      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();

      expect(find.text(l10n.reminderUpdateFailed), findsOneWidget);
      final SwitchListTile tile = tester.widget<SwitchListTile>(
        find.byType(SwitchListTile),
      );
      expect(tile.value, isTrue);
      expect(prefs.getBool(ReminderStore.enabledKey), isTrue);
    });

    testWidgets('a failed time update shows the update failure message', (
      WidgetTester tester,
    ) async {
      await pumpTile(tester);
      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();
      platform.failScheduling = true;

      await tester.tap(find.widgetWithText(ListTile, l10n.reminderTime));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.done));
      await tester.pumpAndSettle();

      expect(find.text(l10n.reminderUpdateFailed), findsOneWidget);
      final SwitchListTile tile = tester.widget<SwitchListTile>(
        find.byType(SwitchListTile),
      );
      expect(tile.value, isTrue);
    });

    testWidgets('a failed reconcile shows the update failure message', (
      WidgetTester tester,
    ) async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        ReminderStore.enabledKey: true,
        ReminderStore.hourKey: 8,
        ReminderStore.minuteKey: 30,
      });
      prefs = await SharedPreferences.getInstance();
      platform = FakeNotificationPlatform(
        failScheduling: true,
        reminderScheduledOnOs: true,
      );

      await pumpTile(tester);
      await tester.pumpAndSettle();

      expect(find.text(l10n.reminderUpdateFailed), findsOneWidget);
      final SwitchListTile tile = tester.widget<SwitchListTile>(
        find.byType(SwitchListTile),
      );
      expect(tile.value, isFalse);
      expect(prefs.getBool(ReminderStore.enabledKey), isFalse);
    });

    testWidgets('schedules the English localized copy', (
      WidgetTester tester,
    ) async {
      final AppLocalizationsEn en = AppLocalizationsEn();
      await pumpTile(tester);

      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();

      expect(platform.scheduled.single.title, en.reminderNotificationTitle);
      expect(platform.scheduled.single.body, en.reminderNotificationBody);
      expect(platform.initialisedChannelName, en.reminderToggle);
      expect(platform.initCalls, 1);
    });

    testWidgets('schedules the Arabic localized copy', (
      WidgetTester tester,
    ) async {
      final AppLocalizationsAr ar = AppLocalizationsAr();
      await pumpTile(tester, locale: const Locale('ar'));

      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();

      expect(platform.scheduled.single.title, ar.reminderNotificationTitle);
      expect(platform.scheduled.single.body, ar.reminderNotificationBody);
      expect(platform.initialisedChannelName, ar.reminderToggle);
      expect(platform.initCalls, 1);
      expect(find.text(ar.reminderToggle), findsOneWidget);
    });

    testWidgets('changing the locale while enabled reschedules with new copy', (
      WidgetTester tester,
    ) async {
      final AppLocalizationsAr ar = AppLocalizationsAr();
      await pumpTile(tester);
      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();
      expect(platform.scheduled, hasLength(1));

      await pumpTile(tester, locale: const Locale('ar'));
      await tester.pumpAndSettle();

      expect(platform.scheduled, hasLength(2));
      expect(platform.scheduled.last.title, ar.reminderNotificationTitle);
      expect(platform.scheduled.last.body, ar.reminderNotificationBody);
      expect(platform.initialisedChannelName, ar.reminderToggle);
    });

    testWidgets('tiles meet the 48x48 tap target and announce switch state', (
      WidgetTester tester,
    ) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await pumpTile(tester);

      final Size toggleSize = tester.getSize(find.byType(SwitchListTile));
      expect(toggleSize.width, greaterThanOrEqualTo(48));
      expect(toggleSize.height, greaterThanOrEqualTo(48));

      final SemanticsNode root = tester.getSemantics(find.byType(Scaffold));
      expect(_toggledNode(root)?.flagsCollection.isToggled, Tristate.isFalse);

      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();

      expect(_toggledNode(root)?.flagsCollection.isToggled, Tristate.isTrue);

      final Size timeSize = tester.getSize(
        find.widgetWithText(ListTile, l10n.reminderTime),
      );
      expect(timeSize.width, greaterThanOrEqualTo(48));
      expect(timeSize.height, greaterThanOrEqualTo(48));

      semantics.dispose();
    });
  });
}

/// The merged switch tile hides the switch's node from the regular semantics
/// tree walk, so walk the debug tree to prove a toggled state is exposed to
/// assistive technology.
SemanticsNode? _toggledNode(SemanticsNode node) {
  if (node.flagsCollection.isToggled != Tristate.none) return node;
  for (final SemanticsNode child in node.debugListChildrenInOrder(
    DebugSemanticsDumpOrder.traversalOrder,
  )) {
    final SemanticsNode? found = _toggledNode(child);
    if (found != null) return found;
  }
  return null;
}

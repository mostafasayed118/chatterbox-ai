import 'dart:async';

import 'package:chat_ai_app/app/listeners/reminder_reconciler.dart';
import 'package:chat_ai_app/core/presentation/providers/storage_providers.dart';
import 'package:chat_ai_app/features/notifications/data/prefs_reminder_store.dart';
import 'package:chat_ai_app/features/notifications/domain/ports/reminder_store.dart';
import 'package:chat_ai_app/features/notifications/presentation/providers/notification_providers.dart';
import 'package:chat_ai_app/features/notifications/presentation/providers/reminder_settings_provider.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../features/notifications/fake_notification_platform.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final AppLocalizationsEn en = AppLocalizationsEn();
  final String fingerprint =
      '${en.reminderNotificationTitle}\u0000${en.reminderNotificationBody}';

  late ProviderContainer container;
  late FakeNotificationPlatform platform;

  Future<void> pumpReconciler(
    WidgetTester tester, {
    Completer<void>? scheduleGate,
  }) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      ReminderStore.enabledKey: true,
      ReminderStore.timeKey: '9:0',
      ReminderStore.languageKey: 'en',
      ReminderStore.copyKey: fingerprint,
    });
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    platform = FakeNotificationPlatform(reminderScheduledOnOs: false)
      ..scheduleGate = scheduleGate;
    container = ProviderContainer(
      overrides: <Override>[
        sharedPreferencesProvider.overrideWithValue(prefs),
        notificationPlatformProvider.overrideWithValue(platform),
        reminderStoreProvider.overrideWith(
          (ref) => PrefsReminderStore(ref.watch(sharedPreferencesProvider)),
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder:
              (BuildContext context, Widget? child) =>
                  ReminderReconciler(child: child ?? const SizedBox.shrink()),
          home: const Scaffold(body: SizedBox.shrink()),
        ),
      ),
    );
  }

  testWidgets('reconciles an enabled reminder once on the first frame', (
    tester,
  ) async {
    await pumpReconciler(tester);
    await tester.pumpAndSettle();

    expect(platform.permissionChecks, 1);
    expect(platform.scheduledChecks, 1);
    expect(
      platform.scheduled,
      hasLength(1),
      reason: 'a missing OS alarm must be restored without opening settings',
    );
    expect(container.read(reminderSettingsProvider).enabled, isTrue);
  });

  testWidgets('a resume reconcile repairs OS drift without rescheduling', (
    tester,
  ) async {
    await pumpReconciler(tester);
    await tester.pumpAndSettle();
    expect(platform.scheduledChecks, 1);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(platform.permissionChecks, 2);
    expect(platform.scheduledChecks, 2);
    expect(
      platform.scheduled,
      hasLength(1),
      reason: 'the restored alarm and copy already match',
    );
  });

  testWidgets('concurrent resumes do not overlap a reconcile in flight', (
    tester,
  ) async {
    final Completer<void> gate = Completer<void>();
    await pumpReconciler(tester, scheduleGate: gate);
    await tester.pump();
    await tester.pump();
    expect(
      platform.scheduledChecks,
      1,
      reason:
          'the first-frame reconcile must reach the OS read before resuming',
    );

    for (var i = 0; i < 2; i++) {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
    }

    expect(
      platform.scheduledChecks,
      1,
      reason: 'a resume while a reconcile is in flight must be skipped',
    );

    gate.complete();
    await tester.pumpAndSettle();

    expect(platform.scheduled, hasLength(1));
    expect(platform.scheduledChecks, 1);
  });
}

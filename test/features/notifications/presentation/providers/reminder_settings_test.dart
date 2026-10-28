import 'dart:async';

import 'package:chat_ai_app/core/presentation/providers/storage_providers.dart';
import 'package:chat_ai_app/features/notifications/data/prefs_reminder_store.dart';
import 'package:chat_ai_app/features/notifications/domain/entities/reminder_settings.dart';
import 'package:chat_ai_app/features/notifications/domain/ports/reminder_store.dart';
import 'package:chat_ai_app/features/notifications/presentation/providers/notification_providers.dart';
import 'package:chat_ai_app/features/notifications/presentation/providers/reminder_settings_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../helpers/fake_notification_platform.dart';

void main() {
  late SharedPreferences prefs;
  late FakeNotificationPlatform platform;
  late ProviderContainer container;

  Future<void> setUpContainer({
    bool supported = true,
    bool permissionResult = true,
    bool permissionGranted = true,
    bool failScheduling = false,
    bool cancelResult = true,
    bool reminderScheduledOnOs = false,
    Map<String, Object> initialValues = const <String, Object>{},
    ReminderStore? store,
  }) async {
    SharedPreferences.setMockInitialValues(initialValues);
    prefs = await SharedPreferences.getInstance();
    platform = FakeNotificationPlatform(
      supported: supported,
      permissionResult: permissionResult,
      permissionGranted: permissionGranted,
      failScheduling: failScheduling,
      cancelResult: cancelResult,
      reminderScheduledOnOs: reminderScheduledOnOs,
    );
    container = ProviderContainer(
      overrides: <Override>[
        sharedPreferencesProvider.overrideWithValue(prefs),
        notificationPlatformProvider.overrideWithValue(platform),
        if (store != null)
          reminderStoreProvider.overrideWithValue(store)
        else
          reminderStoreProvider.overrideWith(
            (ref) => PrefsReminderStore(ref.watch(sharedPreferencesProvider)),
          ),
      ],
    );
    addTearDown(container.dispose);
  }

  ReminderSettings readSettings() => container.read(reminderSettingsProvider);
  ReminderSettingsNotifier readNotifier() =>
      container.read(reminderSettingsProvider.notifier);

  group('ReminderSettingsNotifier', () {
    test('defaults to disabled at 09:00', () async {
      await setUpContainer();

      final ReminderSettings settings = readSettings();
      expect(settings.enabled, isFalse);
      expect(settings.hour, 9);
      expect(settings.minute, 0);
      expect(settings.permissionDenied, isFalse);
    });

    test('enabling requests permission and schedules the reminder', () async {
      await setUpContainer();

      await readNotifier().setEnabled(true);

      expect(platform.permissionRequests, 1);
      expect(platform.scheduled, hasLength(1));
      expect(platform.scheduled.single.hour, 9);
      expect(platform.scheduled.single.minute, 0);
      expect(readSettings().enabled, isTrue);
      expect(readSettings().permissionDenied, isFalse);
      expect(prefs.getBool(ReminderStore.enabledKey), isTrue);
    });

    test('a denied permission keeps the reminder off and flags it', () async {
      await setUpContainer(permissionResult: false);

      await readNotifier().setEnabled(true);

      expect(readSettings().enabled, isFalse);
      expect(readSettings().permissionDenied, isTrue);
      expect(platform.scheduled, isEmpty);
      expect(prefs.getBool(ReminderStore.enabledKey), isFalse);
    });

    test(
      'a scheduling failure keeps the reminder off and reports it',
      () async {
        await setUpContainer(failScheduling: true);

        final bool result = await readNotifier().setEnabled(true);

        expect(result, isFalse);
        expect(readSettings().enabled, isFalse);
        expect(readSettings().permissionDenied, isFalse);
        expect(prefs.getBool(ReminderStore.enabledKey), isNot(true));
        expect(platform.scheduled, isEmpty);
      },
    );

    test(
      'a failed setTime keeps the previous time in state and prefs',
      () async {
        await setUpContainer(
          failScheduling: true,
          initialValues: const <String, Object>{
            ReminderStore.enabledKey: true,
            ReminderStore.hourKey: 9,
            ReminderStore.minuteKey: 0,
          },
        );

        final bool result = await readNotifier().setTime(18, 30);

        expect(result, isFalse);
        expect(readSettings().enabled, isTrue);
        expect(readSettings().hour, 9);
        expect(readSettings().minute, 0);
        expect(prefs.getInt(ReminderStore.hourKey), 9);
        expect(prefs.getInt(ReminderStore.minuteKey), 0);
        expect(platform.scheduled, isEmpty);
      },
    );

    test('disabling cancels the reminder', () async {
      await setUpContainer();
      await readNotifier().setEnabled(true);

      await readNotifier().setEnabled(false);

      expect(platform.cancelCalls, 1);
      expect(readSettings().enabled, isFalse);
      expect(prefs.getBool(ReminderStore.enabledKey), isFalse);
    });

    test('setTime persists and reschedules while enabled', () async {
      await setUpContainer();
      await readNotifier().setEnabled(true);

      await readNotifier().setTime(18, 30);

      expect(prefs.getString(ReminderStore.timeKey), '18:30');
      expect(readSettings().hour, 18);
      expect(readSettings().minute, 30);
      expect(platform.scheduled, hasLength(2));
      expect(platform.scheduled.last.hour, 18);
      expect(platform.scheduled.last.minute, 30);
    });

    test(
      'enabling schedules the localized copy supplied by the caller',
      () async {
        await setUpContainer();

        await readNotifier().setEnabled(
          true,
          title: 'ChatterBox AI',
          body: 'تذكيرك اليومي بالمحادثة.',
          channelName: 'تذكير يومي',
          languageCode: 'ar',
        );

        expect(platform.scheduled, hasLength(1));
        expect(platform.scheduled.single.title, 'ChatterBox AI');
        expect(platform.scheduled.single.body, 'تذكيرك اليومي بالمحادثة.');
        expect(platform.initialisedChannelName, 'تذكير يومي');
        expect(prefs.getString(ReminderStore.languageKey), 'ar');
        expect(readSettings().enabled, isTrue);
      },
    );

    test('setTime reschedules with the localized copy supplied', () async {
      await setUpContainer();
      await readNotifier().setEnabled(
        true,
        title: 'ChatterBox AI',
        body: 'Your daily nudge to chat.',
        channelName: 'Daily reminder',
        languageCode: 'en',
      );

      await readNotifier().setTime(
        18,
        30,
        title: 'ChatterBox AI',
        body: 'تذكيرك اليومي بالمحادثة.',
        channelName: 'تذكير يومي',
        languageCode: 'ar',
      );

      expect(platform.scheduled, hasLength(2));
      expect(platform.scheduled.last.hour, 18);
      expect(platform.scheduled.last.minute, 30);
      expect(platform.scheduled.last.title, 'ChatterBox AI');
      expect(platform.scheduled.last.body, 'تذكيرك اليومي بالمحادثة.');
      expect(platform.initialisedChannelName, 'تذكير يومي');
      expect(prefs.getString(ReminderStore.languageKey), 'ar');
    });

    test(
      'a denied permission disables and cancels even with copy supplied',
      () async {
        await setUpContainer(permissionResult: false);

        await readNotifier().setEnabled(
          true,
          title: 'ChatterBox AI',
          body: 'تذكيرك اليومي بالمحادثة.',
          channelName: 'تذكير يومي',
          languageCode: 'ar',
        );

        expect(readSettings().enabled, isFalse);
        expect(readSettings().permissionDenied, isTrue);
        expect(platform.cancelCalls, 1);
        expect(platform.scheduled, isEmpty);
        expect(prefs.getBool(ReminderStore.enabledKey), isFalse);
        expect(prefs.getString(ReminderStore.languageKey), isNull);
      },
    );

    test('syncLocalizedCopy reschedules when the language changed', () async {
      await setUpContainer();
      await readNotifier().setEnabled(
        true,
        title: 'ChatterBox AI',
        body: 'Your daily nudge to chat.',
        channelName: 'Daily reminder',
        languageCode: 'en',
      );

      await readNotifier().syncLocalizedCopy(
        title: 'ChatterBox AI',
        body: 'تذكيرك اليومي بالمحادثة.',
        channelName: 'تذكير يومي',
        languageCode: 'ar',
      );

      expect(platform.scheduled, hasLength(2));
      expect(platform.scheduled.last.body, 'تذكيرك اليومي بالمحادثة.');
      expect(platform.initialisedChannelName, 'تذكير يومي');
      expect(prefs.getString(ReminderStore.languageKey), 'ar');
    });

    test(
      'syncLocalizedCopy reports failure and keeps the reminder enabled',
      () async {
        await setUpContainer();
        await readNotifier().setEnabled(
          true,
          title: 'ChatterBox AI',
          body: 'Your daily nudge to chat.',
          channelName: 'Daily reminder',
          languageCode: 'en',
        );
        platform.failScheduling = true;

        final bool synced = await readNotifier().syncLocalizedCopy(
          title: 'ChatterBox AI',
          body: 'تذكيرك اليومي بالمحادثة.',
          channelName: 'تذكير يومي',
          languageCode: 'ar',
        );

        expect(synced, isFalse);
        expect(
          readSettings().enabled,
          isTrue,
          reason: 'a failed copy refresh must not claim the reminder is off',
        );
        expect(platform.reminderScheduledOnOs, isTrue);
        expect(prefs.getString(ReminderStore.languageKey), 'en');
      },
    );

    test('syncLocalizedCopy is a no-op when the language matches', () async {
      await setUpContainer();
      await readNotifier().setEnabled(
        true,
        title: 'ChatterBox AI',
        body: 'Your daily nudge to chat.',
        channelName: 'Daily reminder',
        languageCode: 'en',
      );

      await readNotifier().syncLocalizedCopy(
        title: 'ChatterBox AI',
        body: 'Your daily nudge to chat.',
        channelName: 'Daily reminder',
        languageCode: 'en',
      );

      expect(platform.scheduled, hasLength(1));
    });

    test(
      'syncLocalizedCopy is a no-op while the reminder is disabled',
      () async {
        await setUpContainer();

        await readNotifier().syncLocalizedCopy(
          title: 'ChatterBox AI',
          body: 'تذكيرك اليومي بالمحادثة.',
          channelName: 'تذكير يومي',
          languageCode: 'ar',
        );

        expect(platform.scheduled, isEmpty);
        expect(prefs.getString(ReminderStore.languageKey), isNull);
      },
    );

    test('values survive a container rebuild', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final SharedPreferences shared = await SharedPreferences.getInstance();
      final FakeNotificationPlatform fakePlatform = FakeNotificationPlatform();
      final List<Override> overrides = <Override>[
        sharedPreferencesProvider.overrideWithValue(shared),
        notificationPlatformProvider.overrideWithValue(fakePlatform),
        reminderStoreProvider.overrideWith(
          (ref) => PrefsReminderStore(ref.watch(sharedPreferencesProvider)),
        ),
      ];

      final ProviderContainer first = ProviderContainer(overrides: overrides);
      await first.read(reminderSettingsProvider.notifier).setEnabled(true);
      await first.read(reminderSettingsProvider.notifier).setTime(7, 45);
      first.dispose();

      final ProviderContainer second = ProviderContainer(overrides: overrides);
      addTearDown(second.dispose);

      final ReminderSettings settings = second.read(reminderSettingsProvider);
      expect(settings.enabled, isTrue);
      expect(settings.hour, 7);
      expect(settings.minute, 45);
    });

    test(
      'reconcile disables a persisted reminder when permission was revoked',
      () async {
        await setUpContainer(
          permissionGranted: false,
          reminderScheduledOnOs: true,
          initialValues: const <String, Object>{
            ReminderStore.enabledKey: true,
            ReminderStore.hourKey: 8,
            ReminderStore.minuteKey: 30,
          },
        );

        final bool reconciled = await readNotifier().reconcile(
          title: 'ChatterBox AI',
          body: 'Your daily nudge to chat.',
          channelName: 'Daily reminder',
          languageCode: 'en',
        );

        expect(reconciled, isTrue);
        expect(readSettings().enabled, isFalse);
        expect(readSettings().permissionDenied, isTrue);
        expect(prefs.getBool(ReminderStore.enabledKey), isFalse);
        expect(platform.cancelCalls, 1);
        expect(platform.scheduled, isEmpty);
      },
    );

    test(
      'reconcile restores a missing OS alarm with the current copy',
      () async {
        await setUpContainer();
        await readNotifier().setEnabled(
          true,
          title: 'ChatterBox AI',
          body: 'Your daily nudge to chat.',
          channelName: 'Daily reminder',
          languageCode: 'en',
        );
        platform.reminderScheduledOnOs = false;

        final bool reconciled = await readNotifier().reconcile(
          title: 'ChatterBox AI',
          body: 'Your daily nudge to chat.',
          channelName: 'Daily reminder',
          languageCode: 'en',
        );

        expect(reconciled, isTrue);
        expect(platform.scheduled, hasLength(2));
        expect(platform.scheduled.last.body, 'Your daily nudge to chat.');
        expect(readSettings().enabled, isTrue);
        expect(prefs.getBool(ReminderStore.enabledKey), isTrue);
      },
    );

    test(
      'reconcile disables a persisted reminder on an unsupported platform',
      () async {
        await setUpContainer(
          supported: false,
          initialValues: const <String, Object>{
            ReminderStore.enabledKey: true,
            ReminderStore.hourKey: 8,
            ReminderStore.minuteKey: 30,
          },
        );

        final bool reconciled = await readNotifier().reconcile(
          title: 'ChatterBox AI',
          body: 'Your daily nudge to chat.',
          channelName: 'Daily reminder',
          languageCode: 'en',
        );

        expect(reconciled, isTrue);
        expect(readSettings().enabled, isFalse);
        expect(prefs.getBool(ReminderStore.enabledKey), isFalse);
        expect(platform.scheduled, isEmpty);
        expect(platform.permissionChecks, 0);
      },
    );

    test(
      'reconcile refreshes the copy when the body changed in the same language',
      () async {
        await setUpContainer();
        await readNotifier().setEnabled(
          true,
          title: 'ChatterBox AI',
          body: 'Your daily nudge to chat.',
          channelName: 'Daily reminder',
          languageCode: 'en',
        );

        final bool reconciled = await readNotifier().reconcile(
          title: 'ChatterBox AI',
          body: 'Your daily nudge to chat. Tap to reply.',
          channelName: 'Daily reminder',
          languageCode: 'en',
        );

        expect(reconciled, isTrue);
        expect(platform.scheduled, hasLength(2));
        expect(
          platform.scheduled.last.body,
          'Your daily nudge to chat. Tap to reply.',
        );
        expect(prefs.getString(ReminderStore.languageKey), 'en');
      },
    );

    test(
      'reconcile keeps a current OS alarm and copy without rescheduling',
      () async {
        await setUpContainer();
        await readNotifier().setEnabled(
          true,
          title: 'ChatterBox AI',
          body: 'Your daily nudge to chat.',
          channelName: 'Daily reminder',
          languageCode: 'en',
        );

        final bool reconciled = await readNotifier().reconcile(
          title: 'ChatterBox AI',
          body: 'Your daily nudge to chat.',
          channelName: 'Daily reminder',
          languageCode: 'en',
        );

        expect(reconciled, isTrue);
        expect(platform.scheduled, hasLength(1));
        expect(platform.scheduledChecks, 1);
        expect(readSettings().enabled, isTrue);
      },
    );

    test('reconcile clears a transient permissionDenied flag', () async {
      await setUpContainer(permissionResult: false);
      await readNotifier().setEnabled(true);
      expect(readSettings().permissionDenied, isTrue);

      final bool reconciled = await readNotifier().reconcile(
        title: 'ChatterBox AI',
        body: 'Your daily nudge to chat.',
        channelName: 'Daily reminder',
        languageCode: 'en',
      );

      expect(reconciled, isTrue);
      expect(readSettings().permissionDenied, isFalse);
      expect(readSettings().enabled, isFalse);
      expect(platform.scheduled, isEmpty);
    });

    test('reconcile disables and reports a failed reschedule', () async {
      await setUpContainer(
        failScheduling: true,
        reminderScheduledOnOs: true,
        initialValues: const <String, Object>{
          ReminderStore.enabledKey: true,
          ReminderStore.hourKey: 8,
          ReminderStore.minuteKey: 30,
        },
      );

      final bool reconciled = await readNotifier().reconcile(
        title: 'ChatterBox AI',
        body: 'Your daily nudge to chat.',
        channelName: 'Daily reminder',
        languageCode: 'en',
      );

      expect(reconciled, isFalse);
      expect(readSettings().enabled, isFalse);
      expect(prefs.getBool(ReminderStore.enabledKey), isFalse);
      expect(platform.scheduled, isEmpty);
      expect(
        platform.cancelCalls,
        1,
        reason: 'the old alarm must be disarmed before state says off',
      );
      expect(
        platform.reminderScheduledOnOs,
        isFalse,
        reason: 'never leave an armed alarm while the UI reports OFF',
      );
    });

    test(
      'reconcile keeps the reminder on when a revoked permission cannot cancel',
      () async {
        await setUpContainer(
          permissionGranted: false,
          cancelResult: false,
          reminderScheduledOnOs: true,
          initialValues: const <String, Object>{
            ReminderStore.enabledKey: true,
            ReminderStore.hourKey: 8,
            ReminderStore.minuteKey: 30,
          },
        );

        final bool reconciled = await readNotifier().reconcile(
          title: 'ChatterBox AI',
          body: 'Your daily nudge to chat.',
          channelName: 'Daily reminder',
          languageCode: 'en',
        );

        expect(reconciled, isFalse);
        expect(
          readSettings().enabled,
          isTrue,
          reason: 'the alarm may still be armed, so the UI must not say OFF',
        );
        expect(readSettings().permissionDenied, isTrue);
        expect(prefs.getBool(ReminderStore.enabledKey), isTrue);
        expect(platform.cancelCalls, 1);
        expect(platform.reminderScheduledOnOs, isTrue);
      },
    );

    test('reconcile does not treat an unknown permission as denied', () async {
      await setUpContainer(
        reminderScheduledOnOs: true,
        initialValues: const <String, Object>{
          ReminderStore.enabledKey: true,
          ReminderStore.hourKey: 8,
          ReminderStore.minuteKey: 30,
        },
      );
      platform.throwOnEverything = true;

      final bool reconciled = await readNotifier().reconcile(
        title: 'ChatterBox AI',
        body: 'Your daily nudge to chat.',
        channelName: 'Daily reminder',
        languageCode: 'en',
      );

      expect(reconciled, isFalse);
      expect(
        readSettings().enabled,
        isTrue,
        reason: 'a failed platform call must not be presented as denial',
      );
      expect(readSettings().permissionDenied, isFalse);
      expect(platform.cancelCalls, 0);
      expect(prefs.getBool(ReminderStore.enabledKey), isTrue);
    });

    test(
      'reconcile keeps the reminder on when the OS schedule query fails',
      () async {
        await setUpContainer(
          reminderScheduledOnOs: true,
          initialValues: const <String, Object>{
            ReminderStore.enabledKey: true,
            ReminderStore.hourKey: 8,
            ReminderStore.minuteKey: 30,
          },
        );
        platform.throwOnScheduledQuery = true;

        final bool reconciled = await readNotifier().reconcile(
          title: 'ChatterBox AI',
          body: 'Your daily nudge to chat.',
          channelName: 'Daily reminder',
          languageCode: 'en',
        );

        expect(reconciled, isFalse);
        expect(
          readSettings().enabled,
          isTrue,
          reason: 'an unknown OS state must not be reported as OFF',
        );
        expect(platform.scheduled, isEmpty);
        expect(platform.cancelCalls, 0);
        expect(prefs.getBool(ReminderStore.enabledKey), isTrue);
      },
    );

    test(
      'a failed OS query never disarms a reminder when rescheduling fails too',
      () async {
        await setUpContainer(
          failScheduling: true,
          reminderScheduledOnOs: true,
          initialValues: const <String, Object>{
            ReminderStore.enabledKey: true,
            ReminderStore.hourKey: 8,
            ReminderStore.minuteKey: 30,
          },
        );
        platform.throwOnScheduledQuery = true;

        await readNotifier().reconcile(
          title: 'ChatterBox AI',
          body: 'Your daily nudge to chat.',
          channelName: 'Daily reminder',
          languageCode: 'en',
        );

        expect(
          readSettings().enabled,
          isTrue,
          reason: 'a transient platform failure must not turn the setting off',
        );
        expect(prefs.getBool(ReminderStore.enabledKey), isTrue);
        expect(platform.cancelCalls, 0);
        expect(platform.reminderScheduledOnOs, isTrue);
      },
    );

    test(
      'a denied permission that cannot cancel keeps the reminder on',
      () async {
        await setUpContainer(
          permissionResult: false,
          cancelResult: false,
          reminderScheduledOnOs: true,
        );

        final bool enabled = await readNotifier().setEnabled(true);

        expect(enabled, isFalse);
        expect(
          readSettings().enabled,
          isTrue,
          reason: 'an armed alarm must not be hidden behind an OFF switch',
        );
        expect(readSettings().permissionDenied, isTrue);
        expect(platform.cancelCalls, 1);
        expect(platform.reminderScheduledOnOs, isTrue);
        expect(platform.scheduled, isEmpty);
      },
    );

    test(
      'a denied permission with a failed off write does not commit OFF',
      () async {
        final _FakeReminderStore store = _FakeReminderStore(
          initial: const ReminderSnapshot(enabled: true),
        )..failEnabled = true;
        await setUpContainer(
          store: store,
          permissionResult: false,
          reminderScheduledOnOs: true,
          initialValues: const <String, Object>{ReminderStore.enabledKey: true},
        );

        final bool enabled = await readNotifier().setEnabled(true);

        expect(enabled, isFalse);
        expect(
          readSettings().enabled,
          isTrue,
          reason: 'an unconfirmed off write must not be presented as OFF',
        );
        expect(readSettings().permissionDenied, isTrue);
        expect(store.read().enabled, isTrue);
        expect(platform.cancelCalls, 1);
      },
    );

    test('a failed cancel keeps the reminder enabled and reports it', () async {
      await setUpContainer(cancelResult: false);
      await readNotifier().setEnabled(true);

      final bool disabled = await readNotifier().setEnabled(false);

      expect(disabled, isFalse);
      expect(readSettings().enabled, isTrue);
      expect(prefs.getBool(ReminderStore.enabledKey), isTrue);
      expect(platform.cancelCalls, 1);

      platform.throwOnEverything = true;
      expect(await readNotifier().setEnabled(false), isFalse);
      expect(readSettings().enabled, isTrue);
      expect(prefs.getBool(ReminderStore.enabledKey), isTrue);
    });

    test('a disable queued behind an enable cannot be inverted', () async {
      await setUpContainer();
      final Completer<void> gate = Completer<void>();
      platform.scheduleGate = gate;

      final Future<bool> enable = readNotifier().setEnabled(true);
      await pumpEventQueue();
      final Future<bool> disable = readNotifier().setEnabled(false);
      gate.complete();
      await Future.wait(<Future<bool>>[enable, disable]);

      expect(readSettings().enabled, isFalse);
      expect(prefs.getBool(ReminderStore.enabledKey), isFalse);
      expect(platform.cancelCalls, 1);
    });

    test('a setTime queued during a disable cannot turn it back on', () async {
      await setUpContainer();
      await readNotifier().setEnabled(true);
      final Completer<void> gate = Completer<void>();
      platform.scheduleGate = gate;

      final Future<bool> time = readNotifier().setTime(18, 30);
      await pumpEventQueue();
      final Future<bool> disable = readNotifier().setEnabled(false);
      gate.complete();
      await Future.wait(<Future<bool>>[time, disable]);

      expect(readSettings().enabled, isFalse);
      expect(prefs.getBool(ReminderStore.enabledKey), isFalse);
      expect(readSettings().hour, 18);
      expect(readSettings().minute, 30);
    });

    test(
      'the first initialisation uses the localized channel before permission',
      () async {
        await setUpContainer();

        await readNotifier().setEnabled(
          true,
          title: 'ChatterBox AI',
          body: 'تذكيرك اليومي بالمحادثة.',
          channelName: 'تذكير يومي',
          languageCode: 'ar',
        );

        expect(platform.initCalls, 1);
        expect(platform.initialisedChannelName, 'تذكير يومي');
        final int initIndex = platform.events.indexOf('init:تذكير يومي');
        final int permissionIndex = platform.events.indexOf(
          'requestPermission',
        );
        expect(initIndex, greaterThanOrEqualTo(0));
        expect(initIndex, lessThan(permissionIndex));
      },
    );

    test(
      'a failed enabled write keeps the new alarm armed behind the marker',
      () async {
        final _FakeReminderStore store =
            _FakeReminderStore()..failEnabled = true;
        await setUpContainer(store: store);

        final bool enabled = await readNotifier().setEnabled(true);

        expect(enabled, isFalse);
        expect(
          readSettings().enabled,
          isTrue,
          reason: 'an armed alarm must not be shown behind an OFF switch',
        );
        expect(store.read().enabled, isFalse);
        expect(platform.scheduled, hasLength(1));
        expect(platform.cancelCalls, 0);
        expect(platform.reminderScheduledOnOs, isTrue);
        expect(
          store.read().cleanupPending,
          isTrue,
          reason: 'the marker must survive a pref failure so reconcile can act',
        );
      },
    );

    test(
      'the marker left by a failed enabled write is settled by reconcile',
      () async {
        final _FakeReminderStore store =
            _FakeReminderStore()..failEnabled = true;
        await setUpContainer(store: store);

        final bool enabled = await readNotifier().setEnabled(true);

        expect(enabled, isFalse);
        expect(store.read().cleanupPending, isTrue);
        expect(platform.reminderScheduledOnOs, isTrue);

        store.failEnabled = false;
        platform.permissionGranted = false;
        final bool reconciled = await readNotifier().reconcile(
          title: 'ChatterBox AI',
          body: 'Your daily nudge to chat.',
          channelName: 'Daily reminder',
          languageCode: 'en',
        );

        expect(reconciled, isTrue);
        expect(readSettings().enabled, isFalse);
        expect(platform.reminderScheduledOnOs, isFalse);
        expect(store.read().enabled, isFalse);
        expect(store.read().cleanupPending, isFalse);
      },
    );

    test('a failed enabled write never consults the platform cancel', () async {
      final _FakeReminderStore store = _FakeReminderStore()..failEnabled = true;
      await setUpContainer(store: store);
      platform.throwOnCancel = true;

      final bool enabled = await readNotifier().setEnabled(true);

      expect(enabled, isFalse);
      expect(platform.scheduled, hasLength(1));
      expect(platform.reminderScheduledOnOs, isTrue);
      expect(platform.cancelCalls, 0);
      expect(
        readSettings().enabled,
        isTrue,
        reason: 'an armed alarm must not be shown behind an OFF switch',
      );
      expect(store.read().cleanupPending, isTrue);
    });

    test(
      'a failed time write keeps the new alarm armed behind the marker',
      () async {
        final _FakeReminderStore store = _FakeReminderStore()..failTime = true;
        await setUpContainer(store: store);

        final bool enabled = await readNotifier().setEnabled(true);

        expect(enabled, isFalse);
        expect(readSettings().enabled, isTrue);
        expect(platform.scheduled, hasLength(1));
        expect(platform.cancelCalls, 0);
        expect(platform.reminderScheduledOnOs, isTrue);
        expect(store.read().cleanupPending, isTrue);
      },
    );

    test('a throwing preference write is reported, never success', () async {
      final _FakeReminderStore store =
          _FakeReminderStore()..throwOnWrite = true;
      await setUpContainer(store: store);

      final bool enabled = await readNotifier().setEnabled(true);

      expect(enabled, isFalse);
      expect(readSettings().enabled, isFalse);
      expect(
        platform.cancelCalls,
        0,
        reason: 'the write-ahead marker failed, so nothing was scheduled',
      );
      expect(platform.scheduled, isEmpty);
    });

    test(
      'disabling keeps the reminder on when the off write is refused',
      () async {
        final _FakeReminderStore store = _FakeReminderStore(
          initial: const ReminderSnapshot(enabled: true),
        )..failEnabled = true;
        await setUpContainer(
          store: store,
          reminderScheduledOnOs: true,
          initialValues: const <String, Object>{ReminderStore.enabledKey: true},
        );

        final bool disabled = await readNotifier().setEnabled(false);

        expect(disabled, isFalse);
        expect(
          readSettings().enabled,
          isTrue,
          reason: 'a rejected off write must not be committed as success',
        );
        expect(store.read().enabled, isTrue);
        expect(platform.cancelCalls, 1);
      },
    );

    test(
      'a failed enabled write leaves the marker even when cancel would fail',
      () async {
        final _FakeReminderStore store =
            _FakeReminderStore()..failEnabled = true;
        await setUpContainer(store: store, cancelResult: false);

        final bool enabled = await readNotifier().setEnabled(true);

        expect(enabled, isFalse);
        expect(readSettings().enabled, isTrue);
        expect(platform.cancelCalls, 0);
        expect(platform.reminderScheduledOnOs, isTrue);
        expect(
          store.read().cleanupPending,
          isTrue,
          reason: 'the armed alarm needs a durable retry after a restart',
        );
      },
    );

    test(
      'a failed cleanup marker write prevents scheduling and changes nothing',
      () async {
        final _FakeReminderStore store =
            _FakeReminderStore()..failCleanup = true;
        await setUpContainer(store: store);

        final bool enabled = await readNotifier().setEnabled(true);

        expect(enabled, isFalse);
        expect(platform.scheduled, isEmpty);
        expect(platform.cancelCalls, 0);
        expect(readSettings().enabled, isFalse);
        expect(readSettings().hour, 9);
        expect(readSettings().minute, 0);
        expect(store.read().enabled, isFalse);
        expect(store.read().cleanupPending, isFalse);
      },
    );

    test(
      'the cleanup marker is written before scheduling and cleared on failure',
      () async {
        final _FakeReminderStore store = _FakeReminderStore();
        await setUpContainer(store: store, failScheduling: true);
        final Completer<void> gate = Completer<void>();
        platform.scheduleGate = gate;

        final Future<bool> enabling = readNotifier().setEnabled(true);
        await pumpEventQueue();

        expect(
          store.read().cleanupPending,
          isTrue,
          reason: 'the marker must land before the OS alarm can be armed',
        );

        gate.complete();
        expect(await enabling, isFalse);
        expect(store.read().cleanupPending, isFalse);
        expect(platform.scheduled, isEmpty);
      },
    );

    test('a successful schedule clears the write-ahead marker', () async {
      final _FakeReminderStore store = _FakeReminderStore();
      await setUpContainer(store: store);
      final Completer<void> gate = Completer<void>();
      platform.scheduleGate = gate;

      final Future<bool> enabling = readNotifier().setEnabled(true);
      await pumpEventQueue();

      expect(store.read().cleanupPending, isTrue);

      gate.complete();
      expect(await enabling, isTrue);
      expect(store.read().cleanupPending, isFalse);
      expect(store.read().enabled, isTrue);
    });

    test(
      'a stale marker after a successful enable is cleared, not cancelled',
      () async {
        final _FakeReminderStore store = _FakeReminderStore();
        await setUpContainer(store: store);
        await readNotifier().setEnabled(
          true,
          title: 'Chat reminder',
          body: 'Your daily chat reminder is ready.',
          channelName: 'Daily reminder',
          languageCode: 'en',
        );
        expect(store.read().cleanupPending, isFalse);
        expect(await store.setCleanupPending(true), isTrue);

        final bool reconciled = await readNotifier().reconcile(
          title: 'Chat reminder',
          body: 'Your daily chat reminder is ready.',
          channelName: 'Daily reminder',
          languageCode: 'en',
        );

        expect(reconciled, isTrue);
        expect(store.read().cleanupPending, isFalse);
        expect(platform.cancelCalls, 0);
        expect(platform.scheduled, hasLength(1));
        expect(platform.reminderScheduledOnOs, isTrue);
      },
    );

    test(
      'a failed marker clear after a successful enable is settled silently',
      () async {
        final _FakeReminderStore store =
            _FakeReminderStore()..failCleanupClear = true;
        await setUpContainer(store: store);

        expect(
          await readNotifier().setEnabled(
            true,
            title: 'Chat reminder',
            body: 'Your daily chat reminder is ready.',
            channelName: 'Daily reminder',
            languageCode: 'en',
          ),
          isTrue,
        );
        expect(platform.scheduled, hasLength(1));
        expect(
          store.read().cleanupPending,
          isTrue,
          reason: 'the failed clear is harmless but leaves the marker behind',
        );

        store.failCleanupClear = false;
        final bool reconciled = await readNotifier().reconcile(
          title: 'Chat reminder',
          body: 'Your daily chat reminder is ready.',
          channelName: 'Daily reminder',
          languageCode: 'en',
        );

        expect(reconciled, isTrue);
        expect(platform.cancelCalls, 0);
        expect(platform.scheduled, hasLength(1));
        expect(platform.reminderScheduledOnOs, isTrue);
        expect(store.read().cleanupPending, isFalse);
      },
    );

    test(
      'disabling clears the marker only after the cancel is confirmed',
      () async {
        final _FakeReminderStore store = _FakeReminderStore();
        await setUpContainer(store: store);
        await readNotifier().setEnabled(true);
        expect(await store.setCleanupPending(true), isTrue);

        final bool disabled = await readNotifier().setEnabled(false);

        expect(disabled, isTrue);
        expect(platform.cancelCalls, 1);
        expect(store.read().cleanupPending, isFalse);
        expect(platform.reminderScheduledOnOs, isFalse);
      },
    );

    test('a failed disable cancel leaves the marker set', () async {
      final _FakeReminderStore store = _FakeReminderStore();
      await setUpContainer(store: store, cancelResult: false);
      await readNotifier().setEnabled(true);
      expect(await store.setCleanupPending(true), isTrue);

      final bool disabled = await readNotifier().setEnabled(false);

      expect(disabled, isFalse);
      expect(readSettings().enabled, isTrue);
      expect(platform.cancelCalls, 1);
      expect(
        store.read().cleanupPending,
        isTrue,
        reason: 'the alarm may still be armed, so reconcile must retry',
      );
    });

    test('reconcile cancels a marker whose scheduled copy is stale', () async {
      final _FakeReminderStore store = _FakeReminderStore();
      await setUpContainer(store: store);
      await readNotifier().setEnabled(
        true,
        title: 'Chat reminder',
        body: 'Your daily chat reminder is ready.',
        channelName: 'Daily reminder',
        languageCode: 'en',
      );
      expect(await store.setCleanupPending(true), isTrue);

      final bool reconciled = await readNotifier().reconcile(
        title: 'Chat reminder',
        body: 'Your daily chat reminder is ready. Tap to reply.',
        channelName: 'Daily reminder',
        languageCode: 'en',
      );

      expect(reconciled, isTrue);
      expect(platform.cancelCalls, 1);
      expect(platform.scheduled, hasLength(2));
      expect(
        platform.scheduled.last.body,
        'Your daily chat reminder is ready. Tap to reply.',
      );
      expect(store.read().cleanupPending, isFalse);
    });

    test(
      'reconcile disarms a restart-pending alarm and clears the marker',
      () async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        prefs = await SharedPreferences.getInstance();
        platform = FakeNotificationPlatform(cancelResult: false);
        final _FakeReminderStore store =
            _FakeReminderStore()..failEnabled = true;

        final List<Override> overrides = <Override>[
          sharedPreferencesProvider.overrideWithValue(prefs),
          notificationPlatformProvider.overrideWithValue(platform),
          reminderStoreProvider.overrideWithValue(store),
        ];
        final ProviderContainer before = ProviderContainer(
          overrides: overrides,
        );
        expect(
          await before.read(reminderSettingsProvider.notifier).setEnabled(true),
          isFalse,
        );
        expect(store.read().cleanupPending, isTrue);
        before.dispose();

        platform.cancelResult = true;
        final int cancelsBeforeRestart = platform.cancelCalls;
        container = ProviderContainer(overrides: overrides);
        addTearDown(container.dispose);
        expect(
          readSettings().enabled,
          isFalse,
          reason: 'the enabled write never reached the store',
        );

        final bool reconciled = await readNotifier().reconcile(
          title: 'ChatterBox AI',
          body: 'Your daily nudge to chat.',
          channelName: 'Daily reminder',
          languageCode: 'en',
        );

        expect(reconciled, isTrue);
        expect(platform.cancelCalls, cancelsBeforeRestart + 1);
        expect(platform.reminderScheduledOnOs, isFalse);
        expect(store.read().cleanupPending, isFalse);
        expect(readSettings().enabled, isFalse);
        expect(platform.scheduled, hasLength(1));
      },
    );

    test(
      'reconcile retries a cleanup marker the disarm could not clear',
      () async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        prefs = await SharedPreferences.getInstance();
        platform = FakeNotificationPlatform(cancelResult: false);
        final _FakeReminderStore store =
            _FakeReminderStore()..failEnabled = true;

        final List<Override> overrides = <Override>[
          sharedPreferencesProvider.overrideWithValue(prefs),
          notificationPlatformProvider.overrideWithValue(platform),
          reminderStoreProvider.overrideWithValue(store),
        ];
        final ProviderContainer before = ProviderContainer(
          overrides: overrides,
        );
        await before.read(reminderSettingsProvider.notifier).setEnabled(true);
        expect(store.read().cleanupPending, isTrue);
        before.dispose();

        container = ProviderContainer(overrides: overrides);
        addTearDown(container.dispose);

        final bool first = await readNotifier().reconcile(
          title: 'ChatterBox AI',
          body: 'Your daily nudge to chat.',
          channelName: 'Daily reminder',
          languageCode: 'en',
        );

        expect(first, isFalse);
        expect(store.read().cleanupPending, isTrue);
        expect(platform.reminderScheduledOnOs, isTrue);
        expect(readSettings().enabled, isFalse);

        platform.cancelResult = true;
        final int cancelsBeforeRetry = platform.cancelCalls;
        final bool second = await readNotifier().reconcile(
          title: 'ChatterBox AI',
          body: 'Your daily nudge to chat.',
          channelName: 'Daily reminder',
          languageCode: 'en',
        );

        expect(second, isTrue);
        expect(platform.cancelCalls, cancelsBeforeRetry + 1);
        expect(store.read().cleanupPending, isFalse);
        expect(platform.reminderScheduledOnOs, isFalse);
        expect(readSettings().enabled, isFalse);
      },
    );

    test(
      'a cleanup marker never resurrects a disabled reminder preference',
      () async {
        final _FakeReminderStore store = _FakeReminderStore(
          initial: const ReminderSnapshot(enabled: false, cleanupPending: true),
        );
        await setUpContainer(store: store, reminderScheduledOnOs: true);

        final bool reconciled = await readNotifier().reconcile(
          title: 'ChatterBox AI',
          body: 'Your daily nudge to chat.',
          channelName: 'Daily reminder',
          languageCode: 'en',
        );

        expect(reconciled, isTrue);
        expect(platform.cancelCalls, 1);
        expect(store.read().cleanupPending, isFalse);
        expect(readSettings().enabled, isFalse);
        expect(platform.scheduled, isEmpty);
        expect(platform.permissionChecks, 0);
      },
    );
  });
}

/// A [ReminderStore] whose durable writes can be refused or throw.
class _FakeReminderStore implements ReminderStore {
  _FakeReminderStore({ReminderSnapshot? initial})
    : _snapshot = initial ?? const ReminderSnapshot(enabled: false);

  ReminderSnapshot _snapshot;

  bool failEnabled = false;
  bool failTime = false;
  bool failLanguage = false;
  bool failCopy = false;
  bool failCleanup = false;
  bool failCleanupClear = false;
  bool throwOnWrite = false;

  @override
  ReminderSnapshot read() => _snapshot;

  void _maybeThrow() {
    if (throwOnWrite) throw StateError('preferences refused');
  }

  @override
  Future<bool> setEnabled(bool value) async {
    _maybeThrow();
    if (failEnabled) return false;
    _snapshot = ReminderSnapshot(
      enabled: value,
      hour: _snapshot.hour,
      minute: _snapshot.minute,
      languageCode: _snapshot.languageCode,
      copyFingerprint: _snapshot.copyFingerprint,
      cleanupPending: _snapshot.cleanupPending,
    );
    return true;
  }

  @override
  Future<bool> setTime(int hour, int minute) async {
    _maybeThrow();
    if (failTime) return false;
    _snapshot = ReminderSnapshot(
      enabled: _snapshot.enabled,
      hour: hour,
      minute: minute,
      languageCode: _snapshot.languageCode,
      copyFingerprint: _snapshot.copyFingerprint,
      cleanupPending: _snapshot.cleanupPending,
    );
    return true;
  }

  @override
  Future<bool> setLanguage(String code) async {
    _maybeThrow();
    if (failLanguage) return false;
    _snapshot = ReminderSnapshot(
      enabled: _snapshot.enabled,
      hour: _snapshot.hour,
      minute: _snapshot.minute,
      languageCode: code,
      copyFingerprint: _snapshot.copyFingerprint,
      cleanupPending: _snapshot.cleanupPending,
    );
    return true;
  }

  @override
  Future<bool> setCopyFingerprint(String fingerprint) async {
    _maybeThrow();
    if (failCopy) return false;
    _snapshot = ReminderSnapshot(
      enabled: _snapshot.enabled,
      hour: _snapshot.hour,
      minute: _snapshot.minute,
      languageCode: _snapshot.languageCode,
      copyFingerprint: fingerprint,
      cleanupPending: _snapshot.cleanupPending,
    );
    return true;
  }

  @override
  Future<bool> setCleanupPending(bool value) async {
    _maybeThrow();
    if (failCleanup || (failCleanupClear && !value)) return false;
    _snapshot = ReminderSnapshot(
      enabled: _snapshot.enabled,
      hour: _snapshot.hour,
      minute: _snapshot.minute,
      languageCode: _snapshot.languageCode,
      copyFingerprint: _snapshot.copyFingerprint,
      cleanupPending: value,
    );
    return true;
  }
}

import 'package:chat_ai_app/core/storage/storage_providers.dart';
import 'package:chat_ai_app/features/notifications/platform_notifications.dart';
import 'package:chat_ai_app/features/notifications/reminder_settings_provider.dart';
import 'package:chat_ai_app/features/notifications/reminder_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_notification_platform.dart';

void main() {
  late SharedPreferences prefs;
  late FakeNotificationPlatform platform;
  late ProviderContainer container;

  Future<void> setUpContainer({
    bool permissionResult = true,
    bool failScheduling = false,
    Map<String, Object> initialValues = const <String, Object>{},
  }) async {
    SharedPreferences.setMockInitialValues(initialValues);
    prefs = await SharedPreferences.getInstance();
    platform = FakeNotificationPlatform(
      permissionResult: permissionResult,
      failScheduling: failScheduling,
    );
    container = ProviderContainer(
      overrides: <Override>[
        sharedPreferencesProvider.overrideWithValue(prefs),
        notificationPlatformProvider.overrideWithValue(platform),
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

      expect(prefs.getInt(ReminderStore.hourKey), 18);
      expect(prefs.getInt(ReminderStore.minuteKey), 30);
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
  });
}

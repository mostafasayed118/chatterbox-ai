import 'package:chat_ai_app/core/ai/ai_providers.dart';
import 'package:chat_ai_app/features/notifications/platform_notifications.dart';
import 'package:chat_ai_app/features/notifications/reminder_settings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_notification_platform.dart';

void main() {
  late SharedPreferences prefs;
  late FakeNotificationPlatform platform;
  late ProviderContainer container;

  Future<void> setUpContainer({bool permissionResult = true}) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    prefs = await SharedPreferences.getInstance();
    platform = FakeNotificationPlatform(permissionResult: permissionResult);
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
      expect(prefs.getBool('notifications.reminder_enabled'), isTrue);
    });

    test('a denied permission keeps the reminder off and flags it', () async {
      await setUpContainer(permissionResult: false);

      await readNotifier().setEnabled(true);

      expect(readSettings().enabled, isFalse);
      expect(readSettings().permissionDenied, isTrue);
      expect(platform.scheduled, isEmpty);
      expect(prefs.getBool('notifications.reminder_enabled'), isFalse);
    });

    test('disabling cancels the reminder', () async {
      await setUpContainer();
      await readNotifier().setEnabled(true);

      await readNotifier().setEnabled(false);

      expect(platform.cancelCalls, 1);
      expect(readSettings().enabled, isFalse);
      expect(prefs.getBool('notifications.reminder_enabled'), isFalse);
    });

    test('setTime persists and reschedules while enabled', () async {
      await setUpContainer();
      await readNotifier().setEnabled(true);

      await readNotifier().setTime(18, 30);

      expect(prefs.getInt('notifications.reminder_hour'), 18);
      expect(prefs.getInt('notifications.reminder_minute'), 30);
      expect(readSettings().hour, 18);
      expect(readSettings().minute, 30);
      expect(platform.scheduled, hasLength(2));
      expect(platform.scheduled.last.hour, 18);
      expect(platform.scheduled.last.minute, 30);
    });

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

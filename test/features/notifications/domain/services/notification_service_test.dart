import 'package:chat_ai_app/features/notifications/data/platform_notifications.dart';
import 'package:chat_ai_app/features/notifications/domain/services/notification_service.dart';
import 'package:chat_ai_app/features/notifications/presentation/providers/notification_providers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/fake_notification_platform.dart';

void main() {
  group('NotificationService', () {
    test('init is idempotent and forwards the channel name', () async {
      final FakeNotificationPlatform platform = FakeNotificationPlatform();
      final NotificationService service = NotificationService(
        platform: platform,
      );

      await service.init();
      await service.init();

      expect(platform.initCalls, 1);
      expect(
        platform.initialisedChannelName,
        NotificationService.defaultChannelName,
      );
      expect(service.isSupported, isTrue);
    });

    test('concurrent init calls share one platform initialisation', () async {
      final FakeNotificationPlatform platform = FakeNotificationPlatform();
      final NotificationService service = NotificationService(
        platform: platform,
      );

      await Future.wait(<Future<void>>[service.init(), service.init()]);

      expect(platform.initCalls, 1);
    });

    test('a different channel name re-initialises the platform', () async {
      final FakeNotificationPlatform platform = FakeNotificationPlatform();
      final NotificationService service = NotificationService(
        platform: platform,
      );

      await service.init(channelName: 'Daily reminder');
      await service.init(channelName: 'Daily reminder');
      expect(platform.initCalls, 1);

      await service.init(channelName: 'تذكير يومي');
      expect(platform.initCalls, 2);
      expect(platform.initialisedChannelName, 'تذكير يومي');
    });

    test('the first scheduled reminder initialises the platform', () async {
      final FakeNotificationPlatform platform = FakeNotificationPlatform();
      final NotificationService service = NotificationService(
        platform: platform,
      );

      expect(platform.initCalls, 0);
      final bool scheduled = await service.scheduleDailyReminder(
        hour: 8,
        minute: 15,
        title: 'Title',
        body: 'Body',
      );

      expect(scheduled, isTrue);
      expect(platform.initCalls, 1);
      expect(platform.scheduled, hasLength(1));
    });

    test('requestPermission and cancelReminder initialise first', () async {
      final FakeNotificationPlatform platform = FakeNotificationPlatform();
      final NotificationService service = NotificationService(
        platform: platform,
      );

      await service.requestPermission();
      await service.cancelReminder();

      expect(platform.initCalls, 1);
      expect(platform.permissionRequests, 1);
      expect(platform.cancelCalls, 1);
    });

    test('a container-built service schedules without a prior init', () async {
      final FakeNotificationPlatform platform = FakeNotificationPlatform();
      final ProviderContainer container = ProviderContainer(
        overrides: <Override>[
          notificationPlatformProvider.overrideWithValue(platform),
        ],
      );
      addTearDown(container.dispose);

      // Mirrors main(): the service is installed in the ProviderScope without
      // awaiting an initialisation at startup.
      final NotificationService service = container.read(
        notificationServiceProvider,
      );
      final bool scheduled = await service.scheduleDailyReminder(
        hour: 9,
        minute: 0,
        title: 'Title',
        body: 'Body',
      );

      expect(scheduled, isTrue);
      expect(platform.initCalls, 1);
      expect(platform.scheduled, hasLength(1));
    });

    test(
      'scheduleDailyReminder forwards hour, minute, title and body',
      () async {
        final FakeNotificationPlatform platform = FakeNotificationPlatform();
        final NotificationService service = NotificationService(
          platform: platform,
        );

        await service.scheduleDailyReminder(
          hour: 8,
          minute: 15,
          title: 'Title',
          body: 'Body',
        );

        expect(platform.scheduled, hasLength(1));
        final ScheduledReminder reminder = platform.scheduled.single;
        expect(reminder.hour, 8);
        expect(reminder.minute, 15);
        expect(reminder.title, 'Title');
        expect(reminder.body, 'Body');
      },
    );

    test('cancelReminder cancels the platform reminder', () async {
      final FakeNotificationPlatform platform = FakeNotificationPlatform();
      final NotificationService service = NotificationService(
        platform: platform,
      );

      expect(await service.cancelReminder(), isTrue);
      expect(platform.cancelCalls, 1);
    });

    test(
      'cancelReminder reports a rejected cancel instead of claiming it',
      () async {
        final FakeNotificationPlatform platform = FakeNotificationPlatform(
          cancelResult: false,
        );
        final NotificationService service = NotificationService(
          platform: platform,
        );

        expect(await service.cancelReminder(), isFalse);

        platform.throwOnEverything = true;
        expect(await service.cancelReminder(), isFalse);
      },
    );

    test(
      'checkPermission reports the OS permission and fails closed',
      () async {
        final FakeNotificationPlatform platform = FakeNotificationPlatform();
        final NotificationService service = NotificationService(
          platform: platform,
        );

        expect(await service.checkPermission(), isTrue);
        platform.permissionGranted = false;
        expect(await service.checkPermission(), isFalse);

        platform.throwOnEverything = true;
        expect(await service.checkPermission(), isFalse);
      },
    );

    test(
      'isReminderScheduled reports the pending alarm and null when unknown',
      () async {
        final FakeNotificationPlatform platform = FakeNotificationPlatform();
        final NotificationService service = NotificationService(
          platform: platform,
        );

        expect(await service.isReminderScheduled(), isFalse);
        platform.reminderScheduledOnOs = true;
        expect(await service.isReminderScheduled(), isTrue);

        platform.throwOnEverything = true;
        expect(await service.isReminderScheduled(), isNull);
      },
    );

    test(
      'unsupported platforms never claim permission or a schedule',
      () async {
        final FakeNotificationPlatform platform = FakeNotificationPlatform(
          supported: false,
          permissionGranted: true,
          reminderScheduledOnOs: true,
        );
        final NotificationService service = NotificationService(
          platform: platform,
        );

        expect(await service.checkPermission(), isFalse);
        expect(await service.isReminderScheduled(), isFalse);
        expect(await service.cancelReminder(), isTrue);
        expect(platform.permissionChecks, 0);
        expect(platform.scheduledChecks, 0);
        expect(platform.cancelCalls, 0);
      },
    );

    test('requestPermission returns the platform result', () async {
      final FakeNotificationPlatform platform = FakeNotificationPlatform();
      final NotificationService service = NotificationService(
        platform: platform,
      );

      expect(await service.requestPermission(), isTrue);

      platform.permissionResult = false;
      expect(await service.requestPermission(), isFalse);
      expect(platform.permissionRequests, 2);
    });

    test('an unsupported platform makes every method a no-op', () async {
      final FakeNotificationPlatform platform = FakeNotificationPlatform(
        supported: false,
      );
      final NotificationService service = NotificationService(
        platform: platform,
      );

      expect(service.isSupported, isFalse);
      await service.init();
      expect(await service.requestPermission(), isFalse);
      await service.scheduleDailyReminder(
        hour: 9,
        minute: 0,
        title: 'Title',
        body: 'Body',
      );
      await service.cancelReminder();

      expect(platform.initCalls, 0);
      expect(platform.permissionRequests, 0);
      expect(platform.scheduled, isEmpty);
      expect(platform.cancelCalls, 0);
    });

    test('a rejected schedule returns false', () async {
      final FakeNotificationPlatform platform = FakeNotificationPlatform(
        failScheduling: true,
      );
      final NotificationService service = NotificationService(
        platform: platform,
      );

      final bool scheduled = await service.scheduleDailyReminder(
        hour: 9,
        minute: 0,
        title: 'Title',
        body: 'Body',
      );

      expect(scheduled, isFalse);
      expect(platform.scheduled, isEmpty);
    });

    test('the real platform supports Android, iOS and macOS', () {
      addTearDown(() => debugDefaultTargetPlatformOverride = null);

      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      expect(FlutterLocalNotificationsPlatform().isSupported, isTrue);

      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      expect(FlutterLocalNotificationsPlatform().isSupported, isTrue);

      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      expect(FlutterLocalNotificationsPlatform().isSupported, isTrue);

      for (final TargetPlatform unsupported in <TargetPlatform>[
        TargetPlatform.windows,
        TargetPlatform.linux,
        TargetPlatform.fuchsia,
      ]) {
        debugDefaultTargetPlatformOverride = unsupported;
        expect(
          FlutterLocalNotificationsPlatform().isSupported,
          isFalse,
          reason: '$unsupported has no wired reminder support',
        );
      }
    });

    test('a throwing platform never propagates', () async {
      final FakeNotificationPlatform platform = FakeNotificationPlatform(
        throwOnEverything: true,
      );
      final NotificationService service = NotificationService(
        platform: platform,
      );

      await expectLater(service.init(), completes);
      expect(await service.requestPermission(), isFalse);
      await expectLater(
        service.scheduleDailyReminder(
          hour: 9,
          minute: 0,
          title: 'Title',
          body: 'Body',
        ),
        completes,
      );
      await expectLater(service.cancelReminder(), completes);
    });
  });
}

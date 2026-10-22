import 'package:chat_ai_app/features/notifications/notification_service.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_notification_platform.dart';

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

      await service.cancelReminder();

      expect(platform.cancelCalls, 1);
    });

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

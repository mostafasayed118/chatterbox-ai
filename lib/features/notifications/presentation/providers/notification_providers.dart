import 'package:chat_ai_app/features/notifications/domain/ports/notification_platform.dart';
import 'package:chat_ai_app/features/notifications/domain/ports/reminder_store.dart';
import 'package:chat_ai_app/features/notifications/domain/services/notification_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The notification plugin adapter, installed by the composition root.
///
/// The default throws so a missing override fails loudly at the first use
/// instead of silently building an adapter from a layer that may not see it.
final notificationPlatformProvider = Provider<NotificationPlatform>(
  (ref) =>
      throw UnimplementedError(
        'notificationPlatformProvider must be overridden in ProviderScope',
      ),
);

/// The reminder storage adapter, installed by the composition root.
final reminderStoreProvider = Provider<ReminderStore>(
  (ref) =>
      throw UnimplementedError(
        'reminderStoreProvider must be overridden in ProviderScope',
      ),
);

final notificationServiceProvider = Provider<NotificationService>(
  (ref) =>
      NotificationService(platform: ref.watch(notificationPlatformProvider)),
);

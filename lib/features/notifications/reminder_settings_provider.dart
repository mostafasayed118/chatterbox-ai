import 'package:chat_ai_app/features/notifications/notification_service.dart';
import 'package:chat_ai_app/features/notifications/reminder_store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const int _defaultHour = 9;
const int _defaultMinute = 0;

// Fallback for callers without a BuildContext (the widget always supplies the
// localised ARB copy). It keeps the scheduler usable outside the widget tree.
const String _fallbackTitle = 'Chat reminder';
const String _fallbackBody = 'Your daily chat reminder is ready.';

/// Persisted state of the optional daily reminder.
@immutable
class ReminderSettings {
  const ReminderSettings({
    this.enabled = false,
    this.hour = _defaultHour,
    this.minute = _defaultMinute,
    this.permissionDenied = false,
  });

  final bool enabled;
  final int hour;
  final int minute;

  /// True when the user asked for the reminder but the OS denied permission.
  final bool permissionDenied;
}

class ReminderSettingsNotifier extends Notifier<ReminderSettings> {
  @override
  ReminderSettings build() {
    final ReminderSnapshot stored = ref.read(reminderStoreProvider).read();
    return ReminderSettings(
      enabled: stored.enabled,
      hour: stored.hour ?? _defaultHour,
      minute: stored.minute ?? _defaultMinute,
    );
  }

  /// Returns false when the platform rejected the schedule or permission was
  /// denied; in that case neither the store nor state claim a new reminder.
  Future<bool> setEnabled(
    bool enabled, {
    String title = _fallbackTitle,
    String body = _fallbackBody,
    String channelName = NotificationService.defaultChannelName,
    String? languageCode,
  }) async {
    final ReminderStore store = ref.read(reminderStoreProvider);
    final NotificationService service = ref.read(notificationServiceProvider);

    if (enabled) {
      final bool granted = await service.requestPermission();
      if (!granted) {
        // Do not leave a previously scheduled reminder running either.
        return _rescheduleAndCommit(
          store,
          service,
          enabled: false,
          hour: state.hour,
          minute: state.minute,
          permissionDenied: true,
        );
      }
    }

    return _rescheduleAndCommit(
      store,
      service,
      enabled: enabled,
      hour: state.hour,
      minute: state.minute,
      permissionDenied: false,
      title: title,
      body: body,
      channelName: channelName,
      languageCode: enabled ? languageCode : null,
    );
  }

  /// Returns false when the new time could not be scheduled; the old time then
  /// stays in both state and the store.
  Future<bool> setTime(
    int hour,
    int minute, {
    String title = _fallbackTitle,
    String body = _fallbackBody,
    String channelName = NotificationService.defaultChannelName,
    String? languageCode,
  }) async {
    final ReminderStore store = ref.read(reminderStoreProvider);
    final NotificationService service = ref.read(notificationServiceProvider);

    return _rescheduleAndCommit(
      store,
      service,
      enabled: state.enabled,
      hour: hour,
      minute: minute,
      permissionDenied: state.permissionDenied,
      // Nothing is scheduled while disabled, so there is nothing to cancel.
      cancelWhenDisabled: false,
      title: title,
      body: body,
      channelName: channelName,
      languageCode: state.enabled ? languageCode : null,
    );
  }

  /// Reschedules an enabled reminder whose stored copy was written in another
  /// language, so the notification follows the UI language after a change.
  ///
  /// Called by the tile whenever it resolves a new locale. The stored language
  /// makes every later call a no-op, so rebuilding the tile is cheap.
  Future<void> syncLocalizedCopy({
    required String title,
    required String body,
    required String channelName,
    required String languageCode,
  }) async {
    if (!state.enabled) return;
    final ReminderStore store = ref.read(reminderStoreProvider);
    if (store.read().languageCode == languageCode) return;
    final bool scheduled = await _schedule(
      ref.read(notificationServiceProvider),
      hour: state.hour,
      minute: state.minute,
      title: title,
      body: body,
      channelName: channelName,
    );
    if (scheduled) {
      await store.setLanguage(languageCode);
    }
  }

  /// Schedules (or cancels) first and only then commits store + state.
  ///
  /// A failed schedule returns false before touching either, so the UI never
  /// claims a reminder that does not exist.
  Future<bool> _rescheduleAndCommit(
    ReminderStore store,
    NotificationService service, {
    required bool enabled,
    required int hour,
    required int minute,
    required bool permissionDenied,
    bool cancelWhenDisabled = true,
    String title = _fallbackTitle,
    String body = _fallbackBody,
    String channelName = NotificationService.defaultChannelName,
    String? languageCode,
  }) async {
    if (enabled) {
      final bool scheduled = await _schedule(
        service,
        hour: hour,
        minute: minute,
        title: title,
        body: body,
        channelName: channelName,
      );
      if (!scheduled) return false;
    } else if (cancelWhenDisabled) {
      await service.cancelReminder();
    }

    await store.setEnabled(enabled);
    await store.setTime(hour, minute);
    if (languageCode != null && languageCode.isNotEmpty) {
      await store.setLanguage(languageCode);
    }
    state = ReminderSettings(
      enabled: enabled,
      hour: hour,
      minute: minute,
      permissionDenied: permissionDenied,
    );
    return true;
  }

  Future<bool> _schedule(
    NotificationService service, {
    required int hour,
    required int minute,
    required String title,
    required String body,
    required String channelName,
  }) async {
    await service.init(channelName: channelName);
    return service.scheduleDailyReminder(
      hour: hour,
      minute: minute,
      title: title,
      body: body,
    );
  }
}

final reminderSettingsProvider =
    NotifierProvider<ReminderSettingsNotifier, ReminderSettings>(
      ReminderSettingsNotifier.new,
    );

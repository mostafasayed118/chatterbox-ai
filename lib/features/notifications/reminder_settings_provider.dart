import 'dart:async';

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
  /// Serialises every mutation so the last committed state always matches the
  /// last OS operation, even when UI events complete out of order.
  Future<void> _mutationQueue = Future<void>.value();

  @override
  ReminderSettings build() {
    final ReminderSnapshot stored = ref.read(reminderStoreProvider).read();
    return ReminderSettings(
      enabled: stored.enabled,
      hour: stored.hour ?? _defaultHour,
      minute: stored.minute ?? _defaultMinute,
    );
  }

  /// Returns whether the requested outcome was handled truthfully.
  ///
  /// The switch only reports ON while the OS alarm and the durable preference
  /// agree. A denied permission is handled by cancelling and storing OFF; that
  /// path returns true once both are confirmed and conveys the denial through
  /// [ReminderSettings.permissionDenied]. An unconfirmed cancel or write
  /// returns false so the tile can surface the error.
  Future<bool> setEnabled(
    bool enabled, {
    String title = _fallbackTitle,
    String body = _fallbackBody,
    String channelName = NotificationService.defaultChannelName,
    String? languageCode,
  }) {
    return _enqueue(() async {
      final ReminderStore store = ref.read(reminderStoreProvider);
      final NotificationService service = ref.read(notificationServiceProvider);
      final ReminderSettings current = state;

      if (enabled) {
        // Initialise with the localised channel name before the permission
        // prompt: the first prompt is what makes Android create the channel.
        await service.init(channelName: channelName);
        final bool granted = await service.requestPermission(
          channelName: channelName,
        );
        if (!granted) {
          // Do not leave a previously scheduled reminder running either. The
          // switch may only report OFF after the OS confirms the cancel.
          final bool cancelled = await service.cancelReminder();
          if (!cancelled) {
            // The old alarm may still be armed; an OFF switch would be a lie.
            state = ReminderSettings(
              enabled: true,
              hour: current.hour,
              minute: current.minute,
              permissionDenied: true,
            );
            return false;
          }
          // The alarm is confirmed gone; a stale marker no longer protects
          // anything. A failed clear is harmless because reconcile would only
          // cancel and clear again.
          await _write(store, () => store.setCleanupPending(false));
          final bool stored = await _write(
            store,
            () => store.setEnabled(false),
          );
          if (!stored) {
            // The durable OFF could not be confirmed; a cancelled alarm alone
            // must not be presented as a saved preference change.
            state = ReminderSettings(
              enabled: true,
              hour: current.hour,
              minute: current.minute,
              permissionDenied: true,
            );
            return false;
          }
          state = ReminderSettings(
            enabled: false,
            hour: current.hour,
            minute: current.minute,
            permissionDenied: true,
          );
          return true;
        }
      }

      return _rescheduleAndCommit(
        store,
        service,
        enabled: enabled,
        hour: current.hour,
        minute: current.minute,
        permissionDenied: false,
        title: title,
        body: body,
        channelName: channelName,
        languageCode: enabled ? languageCode : null,
      );
    });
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
  }) {
    return _enqueue(() async {
      final ReminderStore store = ref.read(reminderStoreProvider);
      final NotificationService service = ref.read(notificationServiceProvider);
      final ReminderSettings current = state;

      return _rescheduleAndCommit(
        store,
        service,
        enabled: current.enabled,
        hour: hour,
        minute: minute,
        permissionDenied: current.permissionDenied,
        // Nothing is scheduled while disabled, so there is nothing to cancel.
        cancelWhenDisabled: false,
        title: title,
        body: body,
        channelName: channelName,
        languageCode: current.enabled ? languageCode : null,
      );
    });
  }

  /// Reschedules an enabled reminder whose stored copy was written in another
  /// language, so the notification follows the UI language after a change.
  ///
  /// Called by the tile whenever it resolves a new locale. The stored language
  /// makes every later call a no-op, so rebuilding the tile is cheap.
  /// Returns false when the refreshed copy could not be scheduled or stored.
  ///
  /// The reminder stays enabled either way: an existing alarm may still be
  /// armed, so this path never commits OFF.
  Future<bool> syncLocalizedCopy({
    required String title,
    required String body,
    required String channelName,
    required String languageCode,
  }) {
    return _enqueue(() async {
      if (!state.enabled) return true;
      final ReminderStore store = ref.read(reminderStoreProvider);
      if (store.read().languageCode == languageCode) return true;
      final bool scheduled = await _schedule(
        store,
        ref.read(notificationServiceProvider),
        hour: state.hour,
        minute: state.minute,
        title: title,
        body: body,
        channelName: channelName,
      );
      if (!scheduled) return false;
      final bool language = await _write(
        store,
        () => store.setLanguage(languageCode),
      );
      final bool copy = await _write(
        store,
        () => store.setCopyFingerprint(_copyFingerprint(title, body)),
      );
      if (language && copy) {
        // Enabled was durable before this refresh; the write-ahead marker has
        // done its job once the refreshed copy is stored.
        await _write(store, () => store.setCleanupPending(false));
      }
      return language && copy;
    });
  }

  /// Reconciles persisted state with the OS when settings opens.
  ///
  /// Preferences alone never prove a reminder can fire: a revoked permission
  /// or a lost OS alarm turns the persisted "on" into "off" (or back into a
  /// real alarm with the current copy). Returns false when an enabled
  /// reminder could not be restored, so the tile can surface the failure.
  Future<bool> reconcile({
    required String title,
    required String body,
    required String channelName,
    required String languageCode,
  }) {
    return _enqueue(() async {
      final ReminderStore store = ref.read(reminderStoreProvider);
      final NotificationService service = ref.read(notificationServiceProvider);
      final ReminderSettings current = state;

      if (store.read().cleanupPending) {
        // The marker is write-ahead evidence: an alarm may be armed. It is
        // stale when the preference and the OS already agree on a current
        // enabled reminder (for example, the post-success clear failed), so it
        // can be cleared without touching a valid alarm. Anything else (a
        // disabled preference, a missing alarm, or a stale copy) is not
        // trustworthy and must be disarmed before normal reconciliation.
        final ReminderSnapshot marker = store.read();
        final bool holdsCurrentCopy =
            marker.copyFingerprint == _copyFingerprint(title, body) &&
            marker.languageCode == languageCode;
        final bool scheduledNow =
            (await service.isReminderScheduled()) ?? false;
        final bool validArmed =
            marker.enabled && holdsCurrentCopy && scheduledNow;
        if (!validArmed) {
          final bool cancelled = await service.cancelReminder();
          if (!cancelled) return false;
        }
        // A failed clear is harmless: the marker only causes another
        // idempotent check on the next reconcile.
        await _write(store, () => store.setCleanupPending(false));
      }

      if (!service.isSupported) {
        // A platform without scheduling support cannot own an enabled reminder.
        if (store.read().enabled) {
          if (!await _write(store, () => store.setEnabled(false))) return false;
        }
        if (current.enabled || current.permissionDenied) {
          state = ReminderSettings(
            enabled: false,
            hour: current.hour,
            minute: current.minute,
          );
        }
        return true;
      }

      if (!current.enabled) {
        // permissionDenied is transient; opening settings recomputes it.
        if (current.permissionDenied) {
          state = ReminderSettings(
            enabled: false,
            hour: current.hour,
            minute: current.minute,
          );
        }
        return true;
      }

      // The channel is created on the first initialisation, so use the
      // localised name before any permission/schedule call can create it.
      await service.init(channelName: channelName);
      final bool? granted = await service.checkPermissionOrNull();
      if (granted == null) {
        // The platform call failed, so the permission state is unknown. Do not
        // silently treat that as a revocation and disarm a valid reminder.
        return false;
      }
      if (!granted) {
        // A revoked permission is only reconciled after the old alarm is
        // confirmed gone; never report OFF while it may still be armed.
        final bool cancelled = await service.cancelReminder();
        if (!cancelled) {
          state = ReminderSettings(
            enabled: true,
            hour: current.hour,
            minute: current.minute,
            permissionDenied: true,
          );
          return false;
        }
        await _write(store, () => store.setCleanupPending(false));
        if (!await _write(store, () => store.setEnabled(false))) return false;
        state = ReminderSettings(
          enabled: false,
          hour: current.hour,
          minute: current.minute,
          permissionDenied: true,
        );
        return true;
      }

      final ReminderSnapshot snapshot = store.read();
      final String fingerprint = _copyFingerprint(title, body);
      final bool holdsCurrentCopy =
          snapshot.copyFingerprint == fingerprint &&
          snapshot.languageCode == languageCode;
      final bool? onOs = await service.isReminderScheduled();
      if (onOs == null) {
        // The platform query failed, so the OS state is unknown. Rescheduling
        // or rewriting the preference here would turn a working reminder off
        // on a transient error; leave everything alone and retry next open.
        return false;
      }

      if (!onOs || !holdsCurrentCopy) {
        final bool scheduled = await _schedule(
          store,
          service,
          hour: current.hour,
          minute: current.minute,
          title: title,
          body: body,
          channelName: channelName,
        );
        if (!scheduled) {
          // The old alarm may still be armed. Disarm it before any state may
          // claim the reminder is off; otherwise keep the truthful ON state.
          final bool cancelled = await service.cancelReminder();
          if (cancelled) {
            await _write(store, () => store.setCleanupPending(false));
            final bool stored = await _write(
              store,
              () => store.setEnabled(false),
            );
            if (stored) {
              state = ReminderSettings(
                enabled: false,
                hour: current.hour,
                minute: current.minute,
              );
            }
          }
          return false;
        }
        final bool persisted = await _persistEnabledReminder(
          store,
          hour: current.hour,
          minute: current.minute,
          languageCode: languageCode,
          fingerprint: fingerprint,
        );
        if (!persisted) return false;
      } else if (!await _write(store, () => store.setEnabled(true))) {
        return false;
      }

      state = ReminderSettings(
        enabled: true,
        hour: current.hour,
        minute: current.minute,
      );
      return true;
    });
  }

  /// Schedules (or cancels) first and only then commits store + state.
  ///
  /// A failed schedule or cancel returns false before committing, so the UI
  /// never claims a reminder that the OS does not have (or keep) scheduled.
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
        store,
        service,
        hour: hour,
        minute: minute,
        title: title,
        body: body,
        channelName: channelName,
      );
      if (!scheduled) return false;
      final bool persisted = await _persistEnabledReminder(
        store,
        hour: hour,
        minute: minute,
        languageCode: languageCode,
        fingerprint: _copyFingerprint(title, body),
      );
      if (!persisted) return false;
      state = ReminderSettings(
        enabled: true,
        hour: hour,
        minute: minute,
        permissionDenied: permissionDenied,
      );
      return true;
    }

    // Disabling: the OS must confirm the cancel before the durable "off"
    // preference can be written, or a later launch could say OFF while an
    // alarm is still armed.
    if (cancelWhenDisabled) {
      final bool cancelled = await service.cancelReminder();
      if (!cancelled) return false;
      // The OS confirmed the alarm is gone; only now may the write-ahead
      // marker be dropped.
      await _write(store, () => store.setCleanupPending(false));
    }
    final bool enabledWritten = await _write(
      store,
      () => store.setEnabled(false),
    );
    if (!enabledWritten) return false;
    final bool timeWritten = await _write(
      store,
      () => store.setTime(hour, minute),
    );
    state = ReminderSettings(
      enabled: false,
      hour: hour,
      minute: minute,
      permissionDenied: permissionDenied,
    );
    return timeWritten;
  }

  /// Persists an enabled reminder whose alarm is already scheduled.
  ///
  /// Writes the time and copy before the state-bearing enabled flag. When any
  /// write fails the newly armed alarm is deliberately left alone: cancelling
  /// it here used to leave the durable preference and the switch ON with no
  /// alarm until settings reopened. The marker set by [_schedule] plus the ON
  /// state keep the truth recoverable, and the next reconcile either arms or
  /// disarms the reminder. The marker is cleared only after every write lands;
  /// a failed clear is harmless because reconcile recognises the stale marker.
  Future<bool> _persistEnabledReminder(
    ReminderStore store, {
    required int hour,
    required int minute,
    required String fingerprint,
    String? languageCode,
  }) async {
    var written = await _write(store, () => store.setTime(hour, minute));
    if (written && languageCode != null && languageCode.isNotEmpty) {
      written = await _write(store, () => store.setLanguage(languageCode));
    }
    if (written) {
      written = await _write(
        store,
        () => store.setCopyFingerprint(fingerprint),
      );
    }
    if (written) {
      written = await _write(store, () => store.setEnabled(true));
    }
    if (!written) {
      // Keep the newly armed alarm AND its marker. The UI must not claim OFF
      // while the OS may still fire it; reconcile settles the pair later.
      state = ReminderSettings(
        enabled: true,
        hour: hour,
        minute: minute,
        permissionDenied: state.permissionDenied,
      );
      return false;
    }
    // Every enabled preference is durable; the alarm is no longer ambiguous.
    // A failed clear is harmless: reconcile would only cancel and re-arm once.
    await _write(store, () => store.setCleanupPending(false));
    return true;
  }

  /// Treats a throwing store write as a failed write, never as success.
  static Future<bool> _write(
    ReminderStore store,
    Future<bool> Function() action,
  ) async {
    try {
      return await action();
    } on Object {
      return false;
    }
  }

  Future<bool> _schedule(
    ReminderStore store,
    NotificationService service, {
    required int hour,
    required int minute,
    required String title,
    required String body,
    required String channelName,
  }) async {
    // Write-ahead marker: a crash between arming the alarm and persisting
    // "enabled" must still leave evidence a restart can act on. Refuse to arm
    // anything when that evidence cannot be stored first.
    if (!await _write(store, () => store.setCleanupPending(true))) {
      return false;
    }
    await service.init(channelName: channelName);
    final bool scheduled = await service.scheduleDailyReminder(
      hour: hour,
      minute: minute,
      title: title,
      body: body,
    );
    if (!scheduled) {
      await _write(store, () => store.setCleanupPending(false));
    }
    return scheduled;
  }

  Future<T> _enqueue<T>(Future<T> Function() action) {
    final Completer<T> completer = Completer<T>();
    _mutationQueue = _mutationQueue.then<void>((_) async {
      try {
        completer.complete(await action());
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });
    return completer.future;
  }

  static String _copyFingerprint(String title, String body) =>
      '$title\u0000$body';
}

final reminderSettingsProvider =
    NotifierProvider<ReminderSettingsNotifier, ReminderSettings>(
      ReminderSettingsNotifier.new,
    );

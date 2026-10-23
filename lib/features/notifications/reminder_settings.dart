import 'dart:async';

import 'package:chat_ai_app/core/ai/ai_providers.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'notification_service.dart';

const String _enabledKey = 'notifications.reminder_enabled';
const String _hourKey = 'notifications.reminder_hour';
const String _minuteKey = 'notifications.reminder_minute';
const String _languageKey = 'notifications.reminder_language';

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

  ReminderSettings copyWith({
    bool? enabled,
    int? hour,
    int? minute,
    bool? permissionDenied,
  }) {
    return ReminderSettings(
      enabled: enabled ?? this.enabled,
      hour: hour ?? this.hour,
      minute: minute ?? this.minute,
      permissionDenied: permissionDenied ?? this.permissionDenied,
    );
  }
}

class ReminderSettingsNotifier extends Notifier<ReminderSettings> {
  @override
  ReminderSettings build() {
    final SharedPreferences prefs = ref.read(sharedPreferencesProvider);
    return ReminderSettings(
      enabled: prefs.getBool(_enabledKey) ?? false,
      hour: prefs.getInt(_hourKey) ?? _defaultHour,
      minute: prefs.getInt(_minuteKey) ?? _defaultMinute,
    );
  }

  Future<void> setEnabled(
    bool enabled, {
    String title = _fallbackTitle,
    String body = _fallbackBody,
    String channelName = NotificationService.defaultChannelName,
    String? languageCode,
  }) async {
    final SharedPreferences prefs = ref.read(sharedPreferencesProvider);
    final NotificationService service = ref.read(notificationServiceProvider);

    if (!enabled) {
      await service.cancelReminder();
      await prefs.setBool(_enabledKey, false);
      state = state.copyWith(enabled: false, permissionDenied: false);
      return;
    }

    final bool granted = await service.requestPermission();
    if (!granted) {
      // Do not leave a previously scheduled reminder running either.
      await service.cancelReminder();
      await prefs.setBool(_enabledKey, false);
      state = state.copyWith(enabled: false, permissionDenied: true);
      return;
    }

    final bool scheduled = await _schedule(
      service,
      title: title,
      body: body,
      channelName: channelName,
    );
    if (!scheduled) {
      // Never report "on" when nothing was actually scheduled.
      await prefs.setBool(_enabledKey, false);
      state = state.copyWith(enabled: false, permissionDenied: false);
      return;
    }

    await prefs.setBool(_enabledKey, true);
    await _persistLanguage(prefs, languageCode);
    state = state.copyWith(enabled: true, permissionDenied: false);
  }

  Future<void> setTime(
    int hour,
    int minute, {
    String title = _fallbackTitle,
    String body = _fallbackBody,
    String channelName = NotificationService.defaultChannelName,
    String? languageCode,
  }) async {
    final SharedPreferences prefs = ref.read(sharedPreferencesProvider);
    await prefs.setInt(_hourKey, hour);
    await prefs.setInt(_minuteKey, minute);
    state = state.copyWith(hour: hour, minute: minute);
    if (state.enabled) {
      final bool scheduled = await _schedule(
        ref.read(notificationServiceProvider),
        title: title,
        body: body,
        channelName: channelName,
      );
      if (scheduled) {
        await _persistLanguage(prefs, languageCode);
      }
    }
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
    final SharedPreferences prefs = ref.read(sharedPreferencesProvider);
    if (prefs.getString(_languageKey) == languageCode) return;
    final bool scheduled = await _schedule(
      ref.read(notificationServiceProvider),
      title: title,
      body: body,
      channelName: channelName,
    );
    if (scheduled) {
      await prefs.setString(_languageKey, languageCode);
    }
  }

  Future<bool> _schedule(
    NotificationService service, {
    required String title,
    required String body,
    required String channelName,
  }) async {
    await service.init(channelName: channelName);
    return service.scheduleDailyReminder(
      hour: state.hour,
      minute: state.minute,
      title: title,
      body: body,
    );
  }

  Future<void> _persistLanguage(
    SharedPreferences prefs,
    String? languageCode,
  ) async {
    if (languageCode == null || languageCode.isEmpty) return;
    await prefs.setString(_languageKey, languageCode);
  }
}

final reminderSettingsProvider =
    NotifierProvider<ReminderSettingsNotifier, ReminderSettings>(
      ReminderSettingsNotifier.new,
    );

/// Settings tile the app's Settings screen embeds.
class ReminderSettingsTile extends ConsumerStatefulWidget {
  const ReminderSettingsTile({super.key});

  @override
  ConsumerState<ReminderSettingsTile> createState() =>
      _ReminderSettingsTileState();
}

class _ReminderSettingsTileState extends ConsumerState<ReminderSettingsTile> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final AppLocalizations l10n = AppLocalizations.of(context);
    // Rebuilds schedule with the current copy only when the resolved language
    // differs from the one stored with the existing reminder.
    unawaited(
      ref
          .read(reminderSettingsProvider.notifier)
          .syncLocalizedCopy(
            title: l10n.reminderNotificationTitle,
            body: l10n.reminderNotificationBody,
            channelName: l10n.reminderToggle,
            languageCode: Localizations.localeOf(context).languageCode,
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ReminderSettings settings = ref.watch(reminderSettingsProvider);
    final ReminderSettingsNotifier notifier = ref.read(
      reminderSettingsProvider.notifier,
    );
    final ThemeData theme = Theme.of(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        SwitchListTile(
          title: Text(l10n.reminderToggle),
          subtitle: Text(l10n.reminderDescription),
          value: settings.enabled,
          onChanged: (bool value) {
            unawaited(
              notifier.setEnabled(
                value,
                title: l10n.reminderNotificationTitle,
                body: l10n.reminderNotificationBody,
                channelName: l10n.reminderToggle,
                languageCode: Localizations.localeOf(context).languageCode,
              ),
            );
          },
        ),
        if (settings.enabled)
          ListTile(
            title: Text(l10n.reminderTime),
            trailing: Text(
              MaterialLocalizations.of(context).formatTimeOfDay(
                TimeOfDay(hour: settings.hour, minute: settings.minute),
                alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(
                  context,
                ),
              ),
            ),
            onTap: () {
              unawaited(_pickTime(context, l10n, notifier, settings));
            },
          ),
        if (settings.permissionDenied)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Text(
              l10n.notificationPermissionDenied,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _pickTime(
    BuildContext context,
    AppLocalizations l10n,
    ReminderSettingsNotifier notifier,
    ReminderSettings settings,
  ) async {
    final String languageCode = Localizations.localeOf(context).languageCode;
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: settings.hour, minute: settings.minute),
      helpText: l10n.reminderTime,
      cancelText: l10n.cancel,
      confirmText: l10n.done,
    );
    if (picked == null) return;
    await notifier.setTime(
      picked.hour,
      picked.minute,
      title: l10n.reminderNotificationTitle,
      body: l10n.reminderNotificationBody,
      channelName: l10n.reminderToggle,
      languageCode: languageCode,
    );
  }
}

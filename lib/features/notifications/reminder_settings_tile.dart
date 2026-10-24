import 'dart:async';

import 'package:chat_ai_app/features/notifications/notification_service.dart';
import 'package:chat_ai_app/features/notifications/reminder_settings_provider.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Settings tile the app's composition root embeds.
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
    if (!ref.read(notificationServiceProvider).isSupported) return;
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
    final bool supported = ref.watch(notificationServiceProvider).isSupported;
    final ReminderSettings settings = ref.watch(reminderSettingsProvider);
    final ThemeData theme = Theme.of(context);

    if (!supported) {
      // A persisted "on" state from another platform must not claim a reminder
      // exists where the OS cannot schedule one.
      return SwitchListTile(
        title: Text(l10n.reminderToggle),
        subtitle: Text(l10n.notificationsUnsupported),
        value: false,
        onChanged: null,
      );
    }

    final ReminderSettingsNotifier notifier = ref.read(
      reminderSettingsProvider.notifier,
    );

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

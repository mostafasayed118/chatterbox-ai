import 'dart:async';

import 'package:chat_ai_app/features/notifications/domain/entities/reminder_settings.dart';
import 'package:chat_ai_app/features/notifications/presentation/providers/notification_providers.dart';
import 'package:chat_ai_app/features/notifications/presentation/providers/reminder_settings_provider.dart';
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
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String languageCode = Localizations.localeOf(context).languageCode;
    unawaited(
      _reconcile(
        l10n,
        title: l10n.reminderNotificationTitle,
        body: l10n.reminderNotificationBody,
        channelName: l10n.reminderToggle,
        languageCode: languageCode,
      ),
    );
  }

  Future<void> _reconcile(
    AppLocalizations l10n, {
    required String title,
    required String body,
    required String channelName,
    required String languageCode,
  }) async {
    final bool reconciled = await ref
        .read(reminderSettingsProvider.notifier)
        .reconcile(
          title: title,
          body: body,
          channelName: channelName,
          languageCode: languageCode,
        );
    if (!reconciled) _showUpdateFailed(l10n);
  }

  Future<void> _setEnabled(bool enabled, AppLocalizations l10n) async {
    final String languageCode = Localizations.localeOf(context).languageCode;
    final bool updated = await ref
        .read(reminderSettingsProvider.notifier)
        .setEnabled(
          enabled,
          title: l10n.reminderNotificationTitle,
          body: l10n.reminderNotificationBody,
          channelName: l10n.reminderToggle,
          languageCode: languageCode,
        );
    if (!updated) _showUpdateFailed(l10n);
  }

  void _showUpdateFailed(AppLocalizations l10n) {
    if (!mounted) return;
    final String message = l10n.reminderUpdateFailed;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    });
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
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const Divider(height: 32),
          SwitchListTile(
            title: Text(l10n.reminderToggle),
            subtitle: Text(l10n.notificationsUnsupported),
            value: false,
            onChanged: null,
          ),
        ],
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        // The tile owns the rule that introduces it, so it keeps the settings
        // rhythm without the list having to know this tile exists.
        const Divider(height: 32),
        SwitchListTile(
          title: Text(l10n.reminderToggle),
          subtitle: Text(l10n.reminderDescription),
          value: settings.enabled,
          onChanged: (bool value) {
            unawaited(_setEnabled(value, l10n));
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
              unawaited(_pickTime(context, l10n, settings));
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
    final bool updated = await ref
        .read(reminderSettingsProvider.notifier)
        .setTime(
          picked.hour,
          picked.minute,
          title: l10n.reminderNotificationTitle,
          body: l10n.reminderNotificationBody,
          channelName: l10n.reminderToggle,
          languageCode: languageCode,
        );
    if (!updated) _showUpdateFailed(l10n);
  }
}

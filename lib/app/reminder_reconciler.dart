import 'dart:async';

import 'package:chat_ai_app/features/notifications/presentation/providers/reminder_settings_provider.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Reconciles the persisted daily reminder with the OS at launch and resume.
///
/// Mounted below `Localizations`, so the scheduled copy follows the UI
/// language. Failures are deliberately silent here: the settings tile still
/// reports user-initiated failures, and a launch must not show a global error.
class ReminderReconciler extends ConsumerStatefulWidget {
  const ReminderReconciler({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<ReminderReconciler> createState() => _ReminderReconcilerState();
}

class _ReminderReconcilerState extends ConsumerState<ReminderReconciler>
    with WidgetsBindingObserver {
  /// Skips a resume that arrives while the previous reconcile is still
  /// running, so a burst of lifecycle events cannot queue duplicate work.
  bool _inFlight = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_reconcile());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_reconcile());
  }

  Future<void> _reconcile() async {
    if (_inFlight || !mounted) return;
    _inFlight = true;
    try {
      final AppLocalizations l10n = AppLocalizations.of(context);
      await ref
          .read(reminderSettingsProvider.notifier)
          .reconcile(
            title: l10n.reminderNotificationTitle,
            body: l10n.reminderNotificationBody,
            channelName: l10n.reminderToggle,
            languageCode: Localizations.localeOf(context).languageCode,
          );
    } catch (_) {
      // Reconciliation at launch/resume is best effort; never block the app.
    } finally {
      _inFlight = false;
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

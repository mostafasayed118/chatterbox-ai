import 'package:flutter/foundation.dart';

/// Default reminder time when nothing was stored.
const int defaultReminderHour = 9;
const int defaultReminderMinute = 0;

/// Persisted values of the optional daily reminder.
///
/// A null [hour], [minute] or [languageCode] means the value was never stored;
/// the notifier owns the defaults and the localization policy.
class ReminderSnapshot {
  const ReminderSnapshot({
    required this.enabled,
    this.hour,
    this.minute,
    this.languageCode,
    this.copyFingerprint,
    this.cleanupPending = false,
  });

  final bool enabled;
  final int? hour;
  final int? minute;
  final String? languageCode;

  /// Content fingerprint of the scheduled title/body, so opening settings can
  /// refresh copy that changed without a language change.
  final String? copyFingerprint;

  /// True when a scheduled alarm may still be armed but the durable "enabled"
  /// write never landed, so a restart must disarm it before trusting "off".
  final bool cleanupPending;
}

/// Persisted state of the optional daily reminder.
@immutable
class ReminderSettings {
  const ReminderSettings({
    this.enabled = false,
    this.hour = defaultReminderHour,
    this.minute = defaultReminderMinute,
    this.permissionDenied = false,
  });

  final bool enabled;
  final int hour;
  final int minute;

  /// True when the user asked for the reminder but the OS denied permission.
  final bool permissionDenied;
}

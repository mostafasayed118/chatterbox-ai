import 'dart:async';

import 'package:chat_ai_app/core/presentation/providers/storage_providers.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The user's language choice.
///
/// `null` means "follow the system locale", which is what
/// `MaterialApp.locale` expects.
class LocaleNotifier extends Notifier<Locale?> {
  /// Preferences key holding the selected language code.
  static const String storageKey = 'app.locale';

  /// The last locale this notifier confirmed on disk; a failed write rolls
  /// back here instead of to a newer selection that is still in flight.
  Locale? _committed;

  /// Serialises writes so the newest disk value and this notifier's state
  /// always agree, even when an older write completes after a newer one.
  Future<void> _writeQueue = Future<void>.value();

  @override
  Locale? build() {
    _committed = _storedLocale();
    return _committed;
  }

  Locale? _storedLocale() {
    final stored = ref.read(sharedPreferencesProvider).getString(storageKey);
    if (stored == null || stored.isEmpty) return null;
    // A code that is not backed by a delegate would reach the Settings
    // dropdown as a value with no matching item, so fall back to system.
    final bool supported = AppLocalizations.supportedLocales.any(
      (Locale locale) => locale.languageCode == stored,
    );
    return supported ? Locale(stored) : null;
  }

  /// Selects a language, returning whether the choice was persisted.
  Future<bool> select(Locale? locale) {
    state = locale;
    final Completer<bool> result = Completer<bool>();
    _writeQueue = _writeQueue.then<void>((_) async {
      final preferences = ref.read(sharedPreferencesProvider);
      var saved = false;
      try {
        saved =
            locale == null
                ? await preferences.remove(storageKey)
                : await preferences.setString(storageKey, locale.languageCode);
      } on Object {
        saved = false;
      }
      if (saved) _committed = locale;
      state = saved ? locale : _committed;
      result.complete(saved);
    });
    return result.future;
  }
}

final localeProvider = NotifierProvider<LocaleNotifier, Locale?>(
  LocaleNotifier.new,
);

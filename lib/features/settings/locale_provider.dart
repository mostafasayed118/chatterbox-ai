import 'package:chat_ai_app/core/storage/storage_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The user's language choice.
///
/// `null` means "follow the system locale", which is what
/// `MaterialApp.locale` expects.
class LocaleNotifier extends Notifier<Locale?> {
  /// Preferences key holding the selected language code.
  static const String storageKey = 'app.locale';

  @override
  Locale? build() {
    final stored = ref.read(sharedPreferencesProvider).getString(storageKey);
    if (stored == null || stored.isEmpty) return null;
    return Locale(stored);
  }

  Future<void> select(Locale? locale) async {
    state = locale;
    final preferences = ref.read(sharedPreferencesProvider);
    if (locale == null) {
      await preferences.remove(storageKey);
    } else {
      await preferences.setString(storageKey, locale.languageCode);
    }
  }
}

final localeProvider = NotifierProvider<LocaleNotifier, Locale?>(
  LocaleNotifier.new,
);

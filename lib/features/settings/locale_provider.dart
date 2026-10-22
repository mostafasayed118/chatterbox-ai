import 'package:chat_ai_app/core/ai/ai_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const String _localeKey = 'app.locale';

/// The user's language choice.
///
/// `null` means "follow the system locale", which is what
/// `MaterialApp.locale` expects.
class LocaleNotifier extends Notifier<Locale?> {
  @override
  Locale? build() {
    final stored = ref.read(sharedPreferencesProvider).getString(_localeKey);
    if (stored == null || stored.isEmpty) return null;
    return Locale(stored);
  }

  Future<void> select(Locale? locale) async {
    state = locale;
    final preferences = ref.read(sharedPreferencesProvider);
    if (locale == null) {
      await preferences.remove(_localeKey);
    } else {
      await preferences.setString(_localeKey, locale.languageCode);
    }
  }
}

final localeProvider = NotifierProvider<LocaleNotifier, Locale?>(
  LocaleNotifier.new,
);

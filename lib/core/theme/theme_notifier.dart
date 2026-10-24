import 'package:chat_ai_app/core/storage/storage_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Every mode the app supports; the Settings screen renders all of them.
const List<ThemeMode> kThemeModes = <ThemeMode>[
  ThemeMode.light,
  ThemeMode.dark,
  ThemeMode.system,
];

ThemeMode _parseThemeMode(String? stored) => switch (stored) {
  'dark' => ThemeMode.dark,
  'system' => ThemeMode.system,
  _ => ThemeMode.light,
};

/// Holds the active [ThemeMode], persisted across launches.
class ThemeNotifier extends Notifier<ThemeMode> {
  /// Preferences key holding the selected [ThemeMode] name.
  static const String storageKey = 'app.theme_mode';

  @override
  ThemeMode build() => _parseThemeMode(
    ref.read(sharedPreferencesProvider).getString(storageKey),
  );

  /// Sets an explicit theme mode.
  void setTheme(ThemeMode mode) {
    state = mode;
    ref.read(sharedPreferencesProvider).setString(storageKey, mode.name);
  }
}

final themeProvider = NotifierProvider<ThemeNotifier, ThemeMode>(
  ThemeNotifier.new,
);

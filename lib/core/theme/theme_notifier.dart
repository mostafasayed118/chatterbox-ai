import 'package:chat_ai_app/core/ai/ai_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const String _themeKey = 'app.theme_mode';

/// Holds the active [ThemeMode], persisted across launches.
class ThemeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() {
    final stored = _readStored();
    return switch (stored) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      'system' => ThemeMode.system,
      _ => ThemeMode.light,
    };
  }

  /// Defensive: a widget test that forgets the preferences override must not
  /// crash on the very first frame.
  String? _readStored() {
    try {
      return ref.read(sharedPreferencesProvider).getString(_themeKey);
    } catch (_) {
      return null;
    }
  }

  /// Flips between light and dark.
  void toggleTheme() {
    setTheme(state == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark);
  }

  /// Sets an explicit theme mode.
  void setTheme(ThemeMode mode) {
    state = mode;
    try {
      ref.read(sharedPreferencesProvider).setString(_themeKey, mode.name);
    } catch (_) {
      // No preferences (bare widget test); the in-memory choice still applies.
    }
  }
}

final themeProvider = NotifierProvider<ThemeNotifier, ThemeMode>(
  ThemeNotifier.new,
);

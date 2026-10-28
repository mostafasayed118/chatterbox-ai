import 'dart:async';

import 'package:chat_ai_app/core/presentation/providers/storage_providers.dart';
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

  /// The last mode this notifier confirmed on disk; a failed write rolls back
  /// here instead of to a newer selection that is still in flight.
  ThemeMode _committed = ThemeMode.light;

  /// Serialises writes so the newest disk value and this notifier's state
  /// always agree, even when an older write completes after a newer one.
  Future<void> _writeQueue = Future<void>.value();

  @override
  ThemeMode build() {
    _committed = _parseThemeMode(
      ref.read(sharedPreferencesProvider).getString(storageKey),
    );
    return _committed;
  }

  /// Sets an explicit theme mode.
  ///
  /// Returns whether the choice was persisted. A failed or throwing write
  /// restores the last committed mode so the UI never claims a success it lost.
  Future<bool> setTheme(ThemeMode mode) {
    state = mode;
    final Completer<bool> result = Completer<bool>();
    _writeQueue = _writeQueue.then<void>((_) async {
      var saved = false;
      try {
        saved = await ref
            .read(sharedPreferencesProvider)
            .setString(storageKey, mode.name);
      } on Object {
        saved = false;
      }
      if (saved) _committed = mode;
      state = saved ? mode : _committed;
      result.complete(saved);
    });
    return result.future;
  }
}

final themeProvider = NotifierProvider<ThemeNotifier, ThemeMode>(
  ThemeNotifier.new,
);

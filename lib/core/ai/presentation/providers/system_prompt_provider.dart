import 'dart:async';

import 'package:chat_ai_app/core/ai/presentation/providers/advanced_settings_provider.dart';
import 'package:chat_ai_app/core/presentation/providers/storage_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Custom instructions sent as the leading `system` turn of every request.
///
/// The value is stored trimmed. An empty value means "no system turn", so an
/// all-whitespace save is persisted as unset.
class SystemPromptNotifier extends Notifier<String> {
  /// Preferences key holding the saved instructions.
  static const String storageKey = 'ai.system_prompt';

  /// Fallback maximum length when Advanced settings are unavailable.
  static const int maxChars = 200000;

  int get _maxChars =>
      ref.read(advancedSettingsProvider).value?.systemPromptMaxChars ??
      maxChars;

  /// The last value this notifier confirmed on disk; a failed write rolls
  /// back here instead of to a newer value that is still in flight.
  String _committed = '';

  /// Serialises writes so the newest disk value and this notifier's state
  /// always agree, even when an older write completes after a newer one.
  Future<void> _writeQueue = Future<void>.value();

  @override
  String build() {
    final Object? stored = ref.read(sharedPreferencesProvider).get(storageKey);
    _committed = stored is String ? _clamp(stored.trim()) : '';
    return _committed;
  }

  /// Persists [value] trimmed, returning whether the write was confirmed.
  ///
  /// An empty (or all-whitespace) value removes the stored key, so the setting
  /// behaves exactly like an unset prompt. The value is clamped to [maxChars]
  /// here as well as in the Settings field, so a stored or programmatic value
  /// cannot exceed the cap by another path.
  Future<bool> save(String value) => _write(_clamp(value.trim()));

  /// Removes the stored instructions.
  Future<bool> clear() => _write('');

  /// Caps [value] at the configured limit without splitting a surrogate pair.
  String _clamp(String value) {
    final limit = _maxChars;
    if (value.length <= limit) return value;
    var end = limit;
    if (end > 0 && _isHighSurrogate(value.codeUnitAt(end - 1))) end--;
    return value.substring(0, end);
  }

  static bool _isHighSurrogate(int codeUnit) =>
      codeUnit >= 0xD800 && codeUnit <= 0xDBFF;

  Future<bool> _write(String value) {
    state = value;
    final Completer<bool> result = Completer<bool>();
    _writeQueue = _writeQueue.then<void>((_) async {
      final preferences = ref.read(sharedPreferencesProvider);
      var saved = false;
      try {
        saved =
            value.isEmpty
                ? await preferences.remove(storageKey)
                : await preferences.setString(storageKey, value);
      } on Object {
        saved = false;
      }
      if (saved) _committed = value;
      state = saved ? value : _committed;
      result.complete(saved);
    });
    return result.future;
  }
}

final systemPromptProvider = NotifierProvider<SystemPromptNotifier, String>(
  SystemPromptNotifier.new,
);

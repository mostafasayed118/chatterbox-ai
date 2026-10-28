import 'dart:async';

import 'package:chat_ai_app/core/ai/domain/ai_service.dart';
import 'package:chat_ai_app/core/presentation/providers/storage_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The output token budget requested for every completion.
///
/// Only [allowedValues] can be stored. Any other stored value - a hand-edited
/// entry, a different type, or a budget written by another build - falls back
/// to [AiDefaults.maxTokens], so a request can never carry an invalid budget.
class MaxTokensNotifier extends Notifier<int> {
  /// Preferences key holding the selected budget.
  static const String storageKey = 'ai.max_tokens';

  /// Every budget the Settings control offers, smallest first.
  static const List<int> allowedValues = <int>[512, 1024, 2048, 4096];

  /// The last budget this notifier confirmed on disk; a failed write rolls
  /// back here instead of to a newer value that is still in flight.
  int _committed = AiDefaults.maxTokens;

  /// Serialises writes so the newest disk value and this notifier's state
  /// always agree, even when an older write completes after a newer one.
  Future<void> _writeQueue = Future<void>.value();

  @override
  int build() {
    _committed = _stored();
    return _committed;
  }

  int _stored() {
    final Object? stored = ref.read(sharedPreferencesProvider).get(storageKey);
    return stored is int && allowedValues.contains(stored)
        ? stored
        : AiDefaults.maxTokens;
  }

  /// Selects [value], returning whether the choice was persisted.
  ///
  /// A value outside [allowedValues] is refused without touching the state or
  /// the stored budget, so the request path only ever sees a valid value.
  Future<bool> select(int value) {
    if (!allowedValues.contains(value)) return Future<bool>.value(false);
    state = value;
    final Completer<bool> result = Completer<bool>();
    _writeQueue = _writeQueue.then<void>((_) async {
      var saved = false;
      try {
        saved = await ref
            .read(sharedPreferencesProvider)
            .setInt(storageKey, value);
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

final maxTokensProvider = NotifierProvider<MaxTokensNotifier, int>(
  MaxTokensNotifier.new,
);

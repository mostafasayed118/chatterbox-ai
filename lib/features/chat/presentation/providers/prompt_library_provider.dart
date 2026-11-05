import 'dart:math';

import 'package:chat_ai_app/core/presentation/providers/storage_providers.dart';
import 'package:chat_ai_app/features/chat/domain/entities/prompt_template.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The user's reusable prompts, newest first.
class PromptLibraryNotifier extends Notifier<List<PromptTemplate>> {
  static const String storageKey = 'chat.prompt_library';

  List<PromptTemplate> _committed = const <PromptTemplate>[];

  @override
  List<PromptTemplate> build() {
    _committed = promptsFromJson(
      ref.read(sharedPreferencesProvider).getString(storageKey),
    );
    return _committed;
  }

  /// Creates or replaces a prompt and returns whether it reached the store.
  Future<bool> save({
    String? id,
    required String title,
    required String body,
  }) async {
    final trimmedTitle = title.trim();
    final trimmedBody = body.trim();
    if (trimmedTitle.isEmpty || trimmedBody.isEmpty) return false;
    final prompt = PromptTemplate(
      id: id ?? _newId(),
      title: trimmedTitle,
      body: trimmedBody,
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    return _write(upsertPrompt(state, prompt));
  }

  Future<bool> remove(String id) {
    return _write(<PromptTemplate>[
      for (final PromptTemplate prompt in state)
        if (prompt.id != id) prompt,
    ]);
  }

  Future<bool> _write(List<PromptTemplate> next) async {
    state = next;
    var saved = false;
    try {
      saved = await ref
          .read(sharedPreferencesProvider)
          .setString(storageKey, promptsToJson(next));
    } on Object {
      saved = false;
    }
    if (saved) {
      _committed = next;
    } else {
      state = _committed;
    }
    return saved;
  }

  static String _newId() {
    final random = Random.secure();
    return '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}'
        '${random.nextInt(1 << 32).toRadixString(36)}';
  }
}

final promptLibraryProvider =
    NotifierProvider<PromptLibraryNotifier, List<PromptTemplate>>(
      PromptLibraryNotifier.new,
    );

import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/features/chat/domain/ports/conversation_repository.dart';
import 'package:chat_ai_app/features/chat/domain/ports/conversation_store.dart';
import 'package:flutter/foundation.dart';

/// Adapts the new repository to the pre-rewrite [ConversationStore] port.
///
/// The old chat controller keeps the full list in memory and calls `saveAll`
/// with that list, so this bridge is a write-through cache over the paginated
/// repository. It is the Phase 2 safety net; the Phase 4 controller uses the
/// repository directly.
final class RepositoryConversationStore
    implements ConversationStore, PartialConversationStore {
  RepositoryConversationStore(
    this._repository, {
    required List<Conversation> initialConversations,
    String? initialActiveId,
  }) : _cache = List<Conversation>.of(initialConversations),
       _activeId = initialActiveId;

  final ConversationRepository _repository;
  List<Conversation> _cache;
  String? _activeId;

  @override
  List<Conversation> loadAll() => List<Conversation>.unmodifiable(_cache);

  @override
  Future<bool> saveAll(List<Conversation> conversations) async {
    try {
      final incomingIds =
          conversations
              .map((Conversation conversation) => conversation.id)
              .toSet();
      final previous = <String, Conversation>{
        for (final conversation in _cache) conversation.id: conversation,
      };
      final removed = _cache
          .where(
            (Conversation conversation) =>
                !incomingIds.contains(conversation.id),
          )
          .map((Conversation conversation) => conversation.id)
          .toList(growable: false);

      for (final conversation in conversations) {
        final Conversation? old = previous[conversation.id];
        // A full-list save runs after every turn; writing 150 unchanged rows
        // would make each token cost a disk pass. Only a real change goes out.
        if (old != null && _sameConversation(old, conversation)) continue;
        await _repository.save(conversation);
      }
      for (final id in removed) {
        await _repository.delete(id);
      }
      _cache = List<Conversation>.of(conversations);
      return true;
    } on StorageFailure {
      return false;
    }
  }

  static bool _sameConversation(Conversation a, Conversation b) {
    return a.id == b.id &&
        a.title == b.title &&
        a.systemPrompt == b.systemPrompt &&
        a.updatedAtMs == b.updatedAtMs &&
        listEquals(a.messages, b.messages);
  }

  @override
  Future<bool> saveHydrated(List<Conversation> conversations) async {
    try {
      final previous = <String, Conversation>{
        for (final conversation in _cache) conversation.id: conversation,
      };
      for (final conversation in conversations) {
        final Conversation? old = previous[conversation.id];
        if (old != null && _sameConversation(old, conversation)) continue;
        await _repository.save(conversation);
        _upsertCache(conversation);
      }
      return true;
    } on StorageFailure {
      return false;
    }
  }

  @override
  Future<bool> deletePersisted(String id) async {
    try {
      await _repository.delete(id);
      _cache.removeWhere((Conversation conversation) => conversation.id == id);
      return true;
    } on StorageFailure {
      return false;
    }
  }

  void _upsertCache(Conversation conversation) {
    final int index = _cache.indexWhere(
      (Conversation cached) => cached.id == conversation.id,
    );
    if (index == -1) {
      _cache.add(conversation);
    } else {
      _cache[index] = conversation;
    }
  }

  @override
  String? loadActiveId() => _activeId;

  @override
  Future<bool> saveActiveId(String? id) async {
    try {
      await _repository.saveActiveId(id);
      _activeId = id;
      return true;
    } on StorageFailure {
      return false;
    }
  }

  @override
  Future<bool> clear() async {
    try {
      await _repository.clear();
      _cache = <Conversation>[];
      _activeId = null;
      return true;
    } on StorageFailure {
      return false;
    }
  }

  @override
  Future<bool> migrateToEncrypted() async => true;
}

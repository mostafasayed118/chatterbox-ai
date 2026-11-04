import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/features/chat/domain/ports/conversation_repository.dart';
import 'package:chat_ai_app/features/chat/domain/ports/conversation_store.dart';

/// Adapts the new repository to the pre-rewrite [ConversationStore] port.
///
/// The old chat controller keeps the full list in memory and calls `saveAll`
/// with that list, so this bridge is a write-through cache over the paginated
/// repository. It is the Phase 2 safety net; the Phase 4 controller uses the
/// repository directly.
final class RepositoryConversationStore implements ConversationStore {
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
      final removed = _cache
          .where(
            (Conversation conversation) =>
                !incomingIds.contains(conversation.id),
          )
          .map((Conversation conversation) => conversation.id)
          .toList(growable: false);

      for (final conversation in conversations) {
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

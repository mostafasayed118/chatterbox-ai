import 'package:chat_ai_app/features/chat/data/mappers/conversation_hydration.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/features/chat/domain/ports/conversation_store.dart';

/// A [ConversationStore] that never leaves this process.
///
/// Web session-only mode uses it so no chat data reaches SharedPreferences:
/// the history is forgotten when the app closes, by design. Every method is
/// synchronous underneath but keeps the asynchronous interface so callers can
/// swap it for the persistent store.
class MemoryConversationStore implements ConversationStore {
  MemoryConversationStore([List<Conversation>? initial])
    : _conversations = newestFirst(initial ?? const <Conversation>[]);

  List<Conversation> _conversations;
  String? _activeId;

  @override
  List<Conversation> loadAll() =>
      List<Conversation>.unmodifiable(_conversations);

  @override
  Future<bool> saveAll(List<Conversation> conversations) async {
    _conversations = List<Conversation>.unmodifiable(
      newestFirst(conversations),
    );
    return true;
  }

  @override
  String? loadActiveId() => _activeId;

  @override
  Future<bool> saveActiveId(String? id) async {
    _activeId = id;
    return true;
  }

  @override
  Future<bool> clear() async {
    _conversations = const <Conversation>[];
    _activeId = null;
    return true;
  }

  /// Nothing on disk can be plaintext, so there is never anything to migrate.
  @override
  Future<bool> migrateToEncrypted() async => true;
}

import 'package:chat_ai_app/core/storage/conversation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists the conversation threads in local preferences.
///
/// The payload is a small JSON array. That is enough for a chat history of
/// this size and avoids a database dependency; if transcripts grow, swap this
/// class for a SQLite implementation behind the same interface.
class ConversationStore {
  ConversationStore(this._preferences);

  final SharedPreferences _preferences;

  static const String conversationsKey = 'chat.conversations';
  static const String activeIdKey = 'chat.active_conversation_id';

  /// Every saved thread, newest first.
  List<Conversation> loadAll() {
    final raw = _preferences.getString(conversationsKey);
    if (raw == null || raw.isEmpty) return const <Conversation>[];
    final conversations = Conversation.decodeAll(raw);
    conversations.sort((a, b) => b.updatedAtMs.compareTo(a.updatedAtMs));
    return conversations;
  }

  Future<void> saveAll(List<Conversation> conversations) async {
    await _preferences.setString(
      conversationsKey,
      Conversation.encodeAll(conversations),
    );
  }

  String? loadActiveId() => _preferences.getString(activeIdKey);

  Future<void> saveActiveId(String? id) async {
    if (id == null) {
      await _preferences.remove(activeIdKey);
    } else {
      await _preferences.setString(activeIdKey, id);
    }
  }

  Future<void> clear() async {
    await _preferences.remove(conversationsKey);
    await _preferences.remove(activeIdKey);
  }
}

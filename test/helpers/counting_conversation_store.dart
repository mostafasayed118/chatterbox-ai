import 'package:chat_ai_app/core/storage/conversation.dart';
import 'package:chat_ai_app/core/storage/conversation_store.dart';

/// Counts how many times the chat layer wrote the transcript to disk.
class CountingConversationStore extends PrefsConversationStore {
  CountingConversationStore(super.preferences);

  int saves = 0;

  @override
  Future<void> saveAll(List<Conversation> conversations) {
    saves++;
    return super.saveAll(conversations);
  }
}

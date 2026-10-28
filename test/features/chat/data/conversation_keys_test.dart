import 'package:chat_ai_app/features/chat/data/datasources/prefs_conversation_store.dart';
import 'package:chat_ai_app/features/chat/domain/ports/conversation_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('persisted key names never change', () {
    // Importing the datasource pins the implementation to the chat data layer;
    // the keys themselves live only on the port.
    expect(PrefsConversationStore.new, isNotNull);
    expect(ConversationStore.conversationsKey, 'chat.conversations');
    expect(ConversationStore.conversationIdsKey, 'chat.conversation_ids');
    expect(ConversationStore.activeIdKey, 'chat.active_conversation_id');
    expect(
      ConversationStore.deletedConversationIdsKey,
      'chat.deleted_conversation_ids',
    );
    expect(ConversationStore.conversationKeyPrefix, 'chat.conversation.');
    expect(ConversationStore.conversationKey('abc'), 'chat.conversation.abc');
  });
}

import 'package:chat_ai_app/features/chat/domain/entities/chat_state.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('copyWith updates the active thread and clears sending', () {
    const ChatState state = ChatState(
      activeId: 'thread-1',
      sendingConversationId: 'thread-1',
    );

    expect(state.copyWith().activeId, 'thread-1');
    expect(state.copyWith().sendingConversationId, 'thread-1');
    expect(state.copyWith(activeId: 'thread-2').activeId, 'thread-2');
    expect(state.copyWith(clearSending: true).sendingConversationId, isNull);
  });

  test('isActiveSending is false when nothing is sending', () {
    expect(const ChatState(activeId: 'thread').isActiveSending, isFalse);
    expect(const ChatState().isActiveSending, isFalse);
  });

  test('isActiveSending only matches the sending thread', () {
    expect(
      const ChatState(
        activeId: 'a',
        sendingConversationId: 'a',
      ).isActiveSending,
      isTrue,
    );
    expect(
      const ChatState(
        activeId: 'a',
        sendingConversationId: 'b',
      ).isActiveSending,
      isFalse,
    );
  });
}

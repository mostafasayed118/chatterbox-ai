import 'package:chat_ai_app/features/chat_gemini/model/message.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Message', () {
    test('isUser reflects the role', () {
      const Message user = Message(text: 'Hello', role: MessageRole.user);
      const Message assistant = Message(
        text: 'Hello',
        role: MessageRole.assistant,
      );

      expect(user.isUser, isTrue);
      expect(assistant.isUser, isFalse);
    });

    test('status defaults to sent', () {
      const Message message = Message(text: 'Hello', role: MessageRole.user);

      expect(message.status, MessageStatus.sent);
      expect(message.isError, isFalse);
    });

    test('isError is true only for the error status', () {
      const Message failed = Message(
        text: 'boom',
        role: MessageRole.assistant,
        status: MessageStatus.error,
      );

      expect(failed.isError, isTrue);
      expect(
        const Message(text: 'ok', role: MessageRole.assistant).isError,
        isFalse,
      );
    });

    test('copyWith changes only the named field', () {
      const Message original = Message(
        text: 'original',
        role: MessageRole.assistant,
        status: MessageStatus.sent,
        reasoning: 'because',
        error: 'boom',
      );

      final Message copy = original.copyWith(text: 'changed');

      expect(copy.text, 'changed');
      expect(copy.role, MessageRole.assistant);
      expect(copy.status, MessageStatus.sent);
      expect(copy.reasoning, 'because');
      expect(copy.error, 'boom');
    });

    test('copyWith can change role, status, reasoning and error', () {
      const Message original = Message(text: 'body', role: MessageRole.user);

      final Message copy = original.copyWith(
        role: MessageRole.assistant,
        status: MessageStatus.error,
        reasoning: 'thinking',
        error: 'boom',
      );

      expect(copy.text, 'body');
      expect(copy.role, MessageRole.assistant);
      expect(copy.status, MessageStatus.error);
      expect(copy.reasoning, 'thinking');
      expect(copy.error, 'boom');
      expect(copy.isUser, isFalse);
      expect(copy.isError, isTrue);
    });

    test('same field values produce equal messages', () {
      const Message first = Message(
        text: 'body',
        role: MessageRole.user,
        status: MessageStatus.sent,
        reasoning: 'r',
        error: 'e',
      );
      const Message second = Message(
        text: 'body',
        role: MessageRole.user,
        status: MessageStatus.sent,
        reasoning: 'r',
        error: 'e',
      );

      expect(first, second);
      expect(first.hashCode, second.hashCode);
    });

    test('a different text, role or status breaks equality', () {
      const Message base = Message(text: 'body', role: MessageRole.user);

      expect(
        base == const Message(text: 'other', role: MessageRole.user),
        isFalse,
      );
      expect(
        base == const Message(text: 'body', role: MessageRole.assistant),
        isFalse,
      );
      expect(
        base ==
            const Message(
              text: 'body',
              role: MessageRole.user,
              status: MessageStatus.error,
            ),
        isFalse,
      );
    });
  });
}

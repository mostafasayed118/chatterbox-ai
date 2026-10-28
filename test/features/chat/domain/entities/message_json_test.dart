import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Message.toJson', () {
    test('emits the persisted keys and omits absent optionals', () {
      const Message message = Message(text: 'hello', role: MessageRole.user);

      expect(message.toJson(), <String, Object?>{
        'text': 'hello',
        'role': 'user',
        'status': 'sent',
      });
    });

    test('keeps every optional field when set', () {
      const Message message = Message(
        text: 'answer',
        role: MessageRole.assistant,
        status: MessageStatus.error,
        reasoning: 'thought',
        error: 'boom',
        errorCode: ChatErrorCode.network,
        truncated: true,
      );

      expect(message.toJson(), <String, Object?>{
        'text': 'answer',
        'role': 'assistant',
        'status': 'error',
        'reasoning': 'thought',
        'error': 'boom',
        'errorCode': 'network',
        'truncated': true,
      });
    });
  });

  group('Message.fromJson', () {
    test('round-trips a fully populated message', () {
      const Message message = Message(
        text: 'answer',
        role: MessageRole.assistant,
        status: MessageStatus.error,
        reasoning: 'thought',
        error: 'boom',
        errorCode: ChatErrorCode.reasoningBudget,
        truncated: true,
      );

      expect(Message.fromJson(message.toJson()), message);
    });

    test('defaults the role, the status and the optional fields', () {
      final Message? message = Message.fromJson(<String, Object?>{
        'text': 'hello',
        'role': 'user',
      });

      expect(message, const Message(text: 'hello', role: MessageRole.user));
    });

    test('coerces an unknown role and status to the safe defaults', () {
      final Message? message = Message.fromJson(<String, Object?>{
        'text': 'hello',
        'role': 'system',
        'status': 'weird',
      });

      expect(message!.role, MessageRole.user);
      expect(message.status, MessageStatus.sent);
    });

    test('type-checks every optional field', () {
      final Message? message = Message.fromJson(<String, Object?>{
        'text': 'hello',
        'role': 'user',
        'reasoning': 7,
        'error': false,
        'errorCode': 42,
        'truncated': 'yes',
      });

      expect(message!.reasoning, isNull);
      expect(message.error, isNull);
      expect(message.errorCode, isNull);
      expect(message.truncated, isFalse);
    });

    test('only a literal true sets truncated', () {
      bool truncated(Object? value) =>
          Message.fromJson(<String, Object?>{
            'text': 'x',
            'role': 'user',
            'truncated': value,
          })!.truncated;

      expect(truncated(true), isTrue);
      expect(truncated(1), isFalse);
      expect(truncated('true'), isFalse);
      expect(truncated(null), isFalse);
    });

    test('maps every error code by name', () {
      for (final ChatErrorCode code in ChatErrorCode.values) {
        final Message? message = Message.fromJson(<String, Object?>{
          'text': 'x',
          'role': 'assistant',
          'errorCode': code.name,
        });

        expect(message!.errorCode, code);
      }
    });

    test('an unknown error code name degrades to null', () {
      final Message? message = Message.fromJson(<String, Object?>{
        'text': 'x',
        'role': 'assistant',
        'errorCode': 'not-a-code',
      });

      expect(message!.errorCode, isNull);
    });

    test('rejects a record that is not a map', () {
      expect(Message.fromJson(null), isNull);
      expect(Message.fromJson('nope'), isNull);
      expect(Message.fromJson(<Object?>[]), isNull);
    });

    test('rejects a record without a usable text or role', () {
      expect(Message.fromJson(<String, Object?>{}), isNull);
      expect(Message.fromJson(<String, Object?>{'text': 'x'}), isNull);
      expect(Message.fromJson(<String, Object?>{'role': 'user'}), isNull);
      expect(
        Message.fromJson(<String, Object?>{'text': 1, 'role': 'user'}),
        isNull,
      );
      expect(
        Message.fromJson(<String, Object?>{'text': 'x', 'role': 1}),
        isNull,
      );
    });
  });

  group('Conversation JSON delegation', () {
    test('persists the same message record shape', () {
      const Conversation conversation = Conversation(
        id: 'c1',
        title: 'Hello',
        updatedAtMs: 42,
        messages: <Message>[
          Message(text: 'hi', role: MessageRole.user),
          Message(
            text: 'hi back',
            role: MessageRole.assistant,
            reasoning: 'r',
            truncated: true,
          ),
        ],
      );

      final Map<String, Object?> json = conversation.toJson();
      final List<Object?> messages = json['messages']! as List<Object?>;

      expect(messages.first, <String, Object?>{
        'text': 'hi',
        'role': 'user',
        'status': 'sent',
      });
      expect(messages.last, <String, Object?>{
        'text': 'hi back',
        'role': 'assistant',
        'status': 'sent',
        'reasoning': 'r',
        'truncated': true,
      });
    });

    test('round-trips a conversation through encode/decode', () {
      const Conversation conversation = Conversation(
        id: 'c1',
        title: 'Hello',
        updatedAtMs: 42,
        messages: <Message>[
          Message(text: 'hi', role: MessageRole.user),
          Message(
            text: 'hi back',
            role: MessageRole.assistant,
            reasoning: 'r',
            truncated: true,
          ),
        ],
      );

      final Conversation decoded = Conversation.decode(conversation.encode())!;

      expect(decoded.id, 'c1');
      expect(decoded.title, 'Hello');
      expect(decoded.updatedAtMs, 42);
      expect(decoded.messages, conversation.messages);
    });

    test('skips one corrupt message record and keeps the rest', () {
      final Conversation? conversation = Conversation.fromJson(
        <String, Object?>{
          'id': 'c1',
          'updatedAtMs': 1,
          'messages': <Object?>[
            <String, Object?>{'text': 'kept', 'role': 'user'},
            'not-a-message',
            <String, Object?>{'text': 9, 'role': 'user'},
            <String, Object?>{'text': 'also kept', 'role': 'assistant'},
          ],
        },
      );

      expect(conversation!.messages, const <Message>[
        Message(text: 'kept', role: MessageRole.user),
        Message(text: 'also kept', role: MessageRole.assistant),
      ]);
    });
  });
}

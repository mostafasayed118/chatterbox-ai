import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('per-chat instructions round-trip through JSON', () {
    const conversation = Conversation(
      id: 'c1',
      messages: <Message>[],
      updatedAtMs: 10,
      systemPrompt: 'Answer like a pirate.',
    );

    final decoded = Conversation.decode(conversation.encode());

    expect(decoded, isNotNull);
    expect(decoded!.systemPrompt, 'Answer like a pirate.');
  });

  test('a missing or blank instruction decodes as null', () {
    expect(
      Conversation.decode(
        '{"id":"c1","messages":[],"updatedAtMs":1}',
      )!.systemPrompt,
      isNull,
    );
    expect(
      Conversation.decode(
        '{"id":"c1","messages":[],"updatedAtMs":1,"systemPrompt":"   "}',
      )!.systemPrompt,
      isNull,
    );
  });

  test('copyWith sets and clears the instructions', () {
    const conversation = Conversation(
      id: 'c1',
      messages: <Message>[],
      updatedAtMs: 1,
    );

    final withPrompt = conversation.copyWith(systemPrompt: 'Be brief.');
    expect(withPrompt.systemPrompt, 'Be brief.');

    final cleared = withPrompt.copyWith(clearSystemPrompt: true);
    expect(cleared.systemPrompt, isNull);
  });
}

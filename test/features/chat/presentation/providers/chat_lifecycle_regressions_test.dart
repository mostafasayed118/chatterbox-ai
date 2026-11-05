import 'dart:async';

import 'package:chat_ai_app/core/ai/domain/ai_service.dart';
import 'package:chat_ai_app/core/ai/domain/ai_types.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/chat_provider.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/chat_container.dart';
import '../../../../helpers/fake_ai_gateway.dart';

/// Regression tests for the third review: the global send guard and the
/// missing body timeout.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('send guard survives a mutation on another thread', () {
    test('clearing a different thread keeps isSending true', () async {
      final gate = Completer<AiReply>();
      final gateway = FakeAiGateway(replyGate: gate);
      final container = await buildChatContainer(gateway: gateway);

      final notifier = container.read(chatProvider.notifier);
      final aId = container.read(chatProvider).activeId!;
      notifier.newConversation();
      final bId = container.read(chatProvider).activeId!;

      final pending = notifier.send('slow question'); // in B
      await Future<void>.delayed(Duration.zero);
      expect(container.read(chatProvider).isSending, isTrue);

      // Clear the OTHER thread (A) while B is streaming.
      notifier.open(aId);
      notifier.clear();

      expect(
        container.read(chatProvider).isSending,
        isTrue,
        reason: 'a mutation on A must not release the global send slot',
      );

      // Therefore a second concurrent send is refused.
      await notifier.send('should be ignored');
      expect(gateway.requests, hasLength(1), reason: 'no second provider call');

      gate.complete(const AiReply(content: 'answer for B'));
      await pending;

      final state = container.read(chatProvider);
      final b = state.conversations.firstWhere((c) => c.id == bId);
      expect(b.messages.last.text, 'answer for B');
      expect(state.isSending, isFalse);
    });

    test('deleting a different thread keeps isSending true', () async {
      final gate = Completer<AiReply>();
      final gateway = FakeAiGateway(replyGate: gate);
      final container = await buildChatContainer(gateway: gateway);

      final notifier = container.read(chatProvider.notifier);
      final aId = container.read(chatProvider).activeId!;
      notifier.newConversation();
      final bId = container.read(chatProvider).activeId!;

      final pending = notifier.send('slow question');
      await Future<void>.delayed(Duration.zero);

      notifier.deleteConversation(aId);

      expect(container.read(chatProvider).isSending, isTrue);
      await notifier.send('ignored');
      expect(gateway.requests, hasLength(1));

      gate.complete(const AiReply(content: 'ok'));
      await pending;
      expect(
        container
            .read(chatProvider)
            .conversations
            .firstWhere((c) => c.id == bId)
            .messages
            .last
            .text,
        'ok',
      );
    });
  });

  group('blank stream output', () {
    test('a whitespace-only answer leaves no empty bubble', () async {
      final gateway = FakeAiGateway(
        streamEvents: const <AiEvent>[AiDelta(content: '   '), AiFinished()],
      );
      final container = await buildChatContainer(gateway: gateway);

      await container.read(chatProvider.notifier).send('hi');

      final messages = container.read(chatProvider).messages;
      expect(
        messages.where((m) => m.role == MessageRole.assistant && !m.isError),
        isEmpty,
        reason: 'the blank bubble is dropped',
      );
      expect(messages.last.isError, isTrue);
      expect(messages.last.errorCode, ChatErrorCode.unknown);
    });
  });
}

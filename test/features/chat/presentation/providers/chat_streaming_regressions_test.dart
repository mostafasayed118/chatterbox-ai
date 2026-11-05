import 'dart:async';

import 'package:chat_ai_app/core/ai/domain/ai_error.dart';
import 'package:chat_ai_app/core/ai/domain/ai_reply.dart';
import 'package:chat_ai_app/core/ai/domain/ai_types.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/features/chat/data/datasources/prefs_conversation_store.dart';
import 'package:chat_ai_app/core/presentation/providers/storage_providers.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/chat_provider.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/chat_container.dart';
import '../../../../helpers/fake_ai_gateway.dart';

/// Regression tests for the defects found in the second review.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('per-thread cancellation', () {
    test(
      'clearing one thread does not truncate another thread\'s answer',
      () async {
        final gateway = FakeAiGateway();
        final container = await buildChatContainer(gateway: gateway);

        final notifier = container.read(chatProvider.notifier);
        // Thread A gets an answer, then a second thread B is created.
        await notifier.send('a-question');
        final aId = container.read(chatProvider).activeId!;
        notifier.newConversation();
        final bId = container.read(chatProvider).activeId!;
        expect(bId, isNot(aId));

        // Start a streaming request in A, then clear B (a DIFFERENT thread).
        final gate = Completer<AiReply>();
        gateway.replyGate = gate;
        await notifier.open(aId);
        final pending = notifier.send('a-second');
        await Future<void>.delayed(Duration.zero);

        await notifier.open(bId);
        notifier.clear(); // must only affect B
        await notifier.open(aId);

        gate.complete(const AiReply(content: 'answer for A'));
        await pending;

        final state = container.read(chatProvider);
        final a = state.conversations.firstWhere((c) => c.id == aId);
        expect(
          a.messages.last.text,
          'answer for A',
          reason: 'clearing B must not abandon A\'s request',
        );
        final b = state.conversations.firstWhere((c) => c.id == bId);
        expect(b.messages, isEmpty);
      },
    );
  });

  group('mid-stream failures', () {
    test('a partial answer is not left as if it were complete', () async {
      final gateway = FakeAiGateway(
        streamEvents: const <AiEvent>[
          AiDelta(content: 'half an '),
          AiFailure(AiError(AiErrorKind.server)),
        ],
      );
      final container = await buildChatContainer(gateway: gateway);

      await container.read(chatProvider.notifier).send('hi');

      final messages = container.read(chatProvider).messages;
      expect(
        messages.map((m) => m.text),
        isNot(contains('half an ')),
        reason: 'the truncated bubble is removed, not kept as an answer',
      );
      expect(messages.last.isError, isTrue);
      expect(messages.last.errorCode, ChatErrorCode.server);
    });

    test('the error code survives a reload, so it stays localized', () async {
      final gateway = FakeAiGateway(
        error: const AiErrorException(AiError(AiErrorKind.rateLimited)),
      );
      final container = await buildChatContainer(gateway: gateway);

      await container.read(chatProvider.notifier).send('hi');
      final prefs = container.read(sharedPreferencesProvider);

      final saved = PrefsConversationStore(prefs).loadAll().first;
      expect(saved.messages.last.isError, isTrue);
      expect(saved.messages.last.errorCode, ChatErrorCode.rateLimited);

      // A fresh container reads it back with the code intact.
      final second = await buildChatContainer(
        gateway: FakeAiGateway(),
        prefs: prefs,
      );
      final restored = second.read(chatProvider).messages.last;
      expect(restored.errorCode, ChatErrorCode.rateLimited);
    });
  });

  group('errorCode round-trip', () {
    test('every code survives JSON', () {
      for (final code in ChatErrorCode.values) {
        final conversation = Conversation(
          id: 'x',
          updatedAtMs: 1,
          messages: <Message>[
            Message(
              text: 'e',
              role: MessageRole.assistant,
              status: MessageStatus.error,
              error: 'e',
              errorCode: code,
            ),
          ],
        );
        final restored = Conversation.fromJson(conversation.toJson());
        expect(restored!.messages.single.errorCode, code, reason: code.name);
      }
    });
  });
}

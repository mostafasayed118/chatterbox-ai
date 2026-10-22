import 'dart:async';
import 'dart:convert';

import 'package:chat_ai_app/core/ai/ai_providers.dart';
import 'package:chat_ai_app/core/ai/ai_service.dart';
import 'package:chat_ai_app/core/ai/api_config.dart';
import 'package:chat_ai_app/core/ai/river_ai_service.dart';
import 'package:chat_ai_app/core/storage/conversation.dart';
import 'package:chat_ai_app/core/storage/conversation_store.dart';
import 'package:chat_ai_app/features/chat_gemini/model/message.dart';
import 'package:chat_ai_app/features/chat_gemini/providers/chat_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_ai_service.dart';

/// Regression tests for the defects found in the second review.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('per-thread cancellation', () {
    test(
      'clearing one thread does not truncate another thread\'s answer',
      () async {
        final fake = FakeAiService();
        SharedPreferences.setMockInitialValues(<String, Object>{});
        final prefs = await SharedPreferences.getInstance();
        final container = ProviderContainer(
          overrides: <Override>[
            sharedPreferencesProvider.overrideWithValue(prefs),
            aiServiceProvider.overrideWithValue(fake),
          ],
        );
        addTearDown(container.dispose);

        final notifier = container.read(chatProvider.notifier);
        // Thread A gets an answer, then a second thread B is created.
        await notifier.send('a-question');
        final aId = container.read(chatProvider).activeId!;
        notifier.newConversation();
        final bId = container.read(chatProvider).activeId!;
        expect(bId, isNot(aId));

        // Start a streaming request in A, then clear B (a DIFFERENT thread).
        final gate = Completer<AiReply>();
        fake.replyGate = gate;
        notifier.open(aId);
        final pending = notifier.send('a-second');
        await Future<void>.delayed(Duration.zero);

        notifier.open(bId);
        notifier.clear(); // must only affect B
        notifier.open(aId);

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

  group('terminal event deltas', () {
    test('deltas carried by the done event are not dropped', () async {
      final fake = FakeAiService(
        streamChunks: const <AiStreamEvent>[
          AiStreamEvent(contentDelta: 'begin '),
          AiStreamEvent(contentDelta: 'end', done: true, finishReason: 'stop'),
        ],
      );
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: <Override>[
          sharedPreferencesProvider.overrideWithValue(prefs),
          aiServiceProvider.overrideWithValue(fake),
        ],
      );
      addTearDown(container.dispose);

      await container.read(chatProvider.notifier).send('hi');

      expect(container.read(chatProvider).messages.last.text, 'begin end');
    });
  });

  group('mid-stream failures', () {
    Future<ProviderContainer> containerWith(FakeAiService fake) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();
      return ProviderContainer(
        overrides: <Override>[
          sharedPreferencesProvider.overrideWithValue(prefs),
          aiServiceProvider.overrideWithValue(fake),
        ],
      );
    }

    test('a partial answer is not left as if it were complete', () async {
      final fake = FakeAiService(
        streamChunks: const <AiStreamEvent>[
          AiStreamEvent(contentDelta: 'half an '),
        ],
      );
      fake.error = const AiException(AiErrorType.server, 'boom');
      // Make stream() emit the chunk and then fail.
      final container = await containerWith(_FailingAfterChunk(fake));
      addTearDown(container.dispose);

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
      final fake = FakeAiService(
        error: const AiException(AiErrorType.rateLimited, 'slow down'),
      );
      final container = await containerWith(fake);
      addTearDown(container.dispose);

      await container.read(chatProvider.notifier).send('hi');
      final prefs = container.read(sharedPreferencesProvider);

      final saved = ConversationStore(prefs).loadAll().first;
      expect(saved.messages.last.isError, isTrue);
      expect(saved.messages.last.errorCode, ChatErrorCode.rateLimited);

      // A fresh container reads it back with the code intact.
      final second = ProviderContainer(
        overrides: <Override>[
          sharedPreferencesProvider.overrideWithValue(prefs),
          aiServiceProvider.overrideWithValue(FakeAiService()),
        ],
      );
      addTearDown(second.dispose);
      final restored = second.read(chatProvider).messages.last;
      expect(restored.errorCode, ChatErrorCode.rateLimited);
    });
  });

  group('SSE error frames', () {
    test('an error frame inside the stream becomes an AiException', () async {
      final service = RiverAiService(
        config: const ApiConfig(
          baseUrl: 'https://api.river.ai/v1',
          apiKey: 'k',
        ),
        httpClient: MockClient.streaming((request, bodyStream) async {
          const sse =
              'data: {"choices":[{"index":0,"delta":{"content":"part"}}]}\n\n'
              'data: {"error":{"message":"upstream died"}}\n\n';
          return http.StreamedResponse(
            Stream<List<int>>.value(utf8.encode(sse)),
            200,
          );
        }),
      );
      addTearDown(service.dispose);

      final seen = <String>[];
      await expectLater(
        service
            .stream(
              modelId: 'deepseek-ai/DeepSeek-V4.1-Flash',
              history: const <AiTurn>[AiTurn(role: 'user', content: 'hi')],
            )
            .map((e) => e.contentDelta)
            .where((d) => d.isNotEmpty)
            .forEach(seen.add),
        throwsA(
          isA<AiException>().having(
            (e) => e.message,
            'message',
            contains('upstream died'),
          ),
        ),
      );
      expect(seen, <String>['part'], reason: 'deltas before the error arrive');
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

/// Emits its chunks, then fails - simulating a provider that dies mid-answer.
class _FailingAfterChunk extends FakeAiService {
  _FailingAfterChunk(FakeAiService template)
    : super(streamChunks: template.streamChunks);

  @override
  Stream<AiStreamEvent> stream({
    required String modelId,
    required List<AiTurn> history,
    int maxTokens = 1024,
  }) async* {
    for (final chunk in streamChunks ?? const <AiStreamEvent>[]) {
      yield chunk;
    }
    throw const AiException(AiErrorType.server, 'boom');
  }
}

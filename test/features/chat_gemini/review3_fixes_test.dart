import 'dart:async';
import 'dart:convert';

import 'package:chat_ai_app/core/ai/ai_providers.dart';
import 'package:chat_ai_app/core/ai/ai_service.dart';
import 'package:chat_ai_app/core/ai/api_config.dart';
import 'package:chat_ai_app/core/ai/river_ai_service.dart';
import 'package:chat_ai_app/features/chat_gemini/model/message.dart';
import 'package:chat_ai_app/features/chat_gemini/providers/chat_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_ai_service.dart';

/// Regression tests for the third review: the global send guard and the
/// missing body timeout.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('send guard survives a mutation on another thread', () {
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

    test('clearing a different thread keeps isSending true', () async {
      final gate = Completer<AiReply>();
      final fake = FakeAiService(replyGate: gate);
      final container = await containerWith(fake);
      addTearDown(container.dispose);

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
      unawaited(notifier.send('should be ignored'));
      expect(fake.calls, hasLength(1), reason: 'no second provider call');

      gate.complete(const AiReply(content: 'answer for B'));
      await pending;

      final state = container.read(chatProvider);
      final b = state.conversations.firstWhere((c) => c.id == bId);
      expect(b.messages.last.text, 'answer for B');
      expect(state.isSending, isFalse);
    });

    test('deleting a different thread keeps isSending true', () async {
      final gate = Completer<AiReply>();
      final fake = FakeAiService(replyGate: gate);
      final container = await containerWith(fake);
      addTearDown(container.dispose);

      final notifier = container.read(chatProvider.notifier);
      final aId = container.read(chatProvider).activeId!;
      notifier.newConversation();
      final bId = container.read(chatProvider).activeId!;

      final pending = notifier.send('slow question');
      await Future<void>.delayed(Duration.zero);

      notifier.deleteConversation(aId);

      expect(container.read(chatProvider).isSending, isTrue);
      unawaited(notifier.send('ignored'));
      expect(fake.calls, hasLength(1));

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

  group('stream body timeout', () {
    test('a provider that sends headers then goes silent errors out', () async {
      // A body that opens and then never emits AND never closes - the exact
      // shape of a stalled provider. (Stream.empty() would close immediately
      // and take the "provider closed without [DONE]" path instead.)
      final body = StreamController<List<int>>();
      addTearDown(body.close);
      final service = RiverAiService(
        config: const ApiConfig(
          baseUrl: 'https://api.river.ai/v1',
          apiKey: 'k',
        ),
        timeout: const Duration(milliseconds: 120),
        httpClient: MockClient.streaming((request, bodyStream) async {
          return http.StreamedResponse(body.stream, 200);
        }),
      );
      addTearDown(service.dispose);

      final stopwatch = Stopwatch()..start();
      await expectLater(
        service
            .stream(
              modelId: 'deepseek-ai/DeepSeek-V4.1-Flash',
              history: const <AiTurn>[AiTurn(role: 'user', content: 'hi')],
            )
            .toList(),
        throwsA(
          isA<AiException>().having((e) => e.type, 'type', AiErrorType.network),
        ),
      );
      stopwatch.stop();
      expect(
        stopwatch.elapsedMilliseconds,
        lessThan(5000),
        reason: 'the idle timeout must fire, not hang',
      );
    });

    test('a normal stream is unaffected by the idle timeout', () async {
      final service = RiverAiService(
        config: const ApiConfig(
          baseUrl: 'https://api.river.ai/v1',
          apiKey: 'k',
        ),
        timeout: const Duration(milliseconds: 500),
        httpClient: MockClient.streaming((request, bodyStream) async {
          const sse =
              'data: {"choices":[{"index":0,"delta":{"content":"ok"}}]}\n\n'
              'data: [DONE]\n\n';
          return http.StreamedResponse(
            Stream<List<int>>.value(utf8.encode(sse)),
            200,
          );
        }),
      );
      addTearDown(service.dispose);

      final events =
          await service
              .stream(
                modelId: 'deepseek-ai/DeepSeek-V4.1-Flash',
                history: const <AiTurn>[AiTurn(role: 'user', content: 'hi')],
              )
              .toList();

      expect(events.map((e) => e.contentDelta).join(), 'ok');
    });
  });

  group('blank stream output', () {
    test('a whitespace-only answer leaves no empty bubble', () async {
      final fake = FakeAiService(
        streamChunks: const <AiStreamEvent>[
          AiStreamEvent(contentDelta: '   '),
          AiStreamEvent(done: true),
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

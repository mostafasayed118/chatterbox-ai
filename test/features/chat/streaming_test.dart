import 'dart:async';
import 'dart:convert';

import 'package:chat_ai_app/core/ai/ai_model.dart';
import 'package:chat_ai_app/core/ai/ai_service.dart';
import 'package:chat_ai_app/core/ai/api_config.dart';
import 'package:chat_ai_app/core/ai/river_ai_service.dart';
import 'package:chat_ai_app/core/chat/message.dart';
import 'package:chat_ai_app/core/storage/conversation_store.dart';
import 'package:chat_ai_app/core/storage/storage_providers.dart';
import 'package:chat_ai_app/features/chat/providers/chat_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../../helpers/chat_container.dart';
import '../../helpers/fake_ai_service.dart';

/// Server-sent-event frames exactly as River emits them.
String _sse(List<String> frames) {
  final buffer = StringBuffer();
  for (final frame in frames) {
    buffer.write('data: $frame\n\n');
  }
  buffer.write('data: [DONE]\n\n');
  return buffer.toString();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('RiverAiService.stream', () {
    RiverAiService serviceWith(
      MockClientStreamHandler handler, {
      String apiKey = 'test-key',
    }) {
      return RiverAiService(
        config: ApiConfig(baseUrl: 'https://api.river.ai/v1', apiKey: apiKey),
        httpClient: MockClient.streaming(handler),
      );
    }

    test('decodes SSE frames into content deltas', () async {
      final service = serviceWith((request, bodyStream) async {
        final sse = _sse(<String>[
          // dart format off
          '{"choices":[{"index":0,"delta":{"role":"assistant","content":"Hel"}}]}',
          '{"choices":[{"index":0,"delta":{"content":"lo "}}]}',
          '{"choices":[{"index":0,"delta":{"content":"there"},"finish_reason":"stop"}]}',
          // dart format on
        ]);
        return http.StreamedResponse(
          Stream<List<int>>.value(utf8.encode(sse)),
          200,
        );
      });
      addTearDown(service.dispose);

      final events =
          await service
              .stream(
                modelId: 'deepseek-ai/DeepSeek-V4.1-Flash',
                history: const <AiTurn>[AiTurn(role: 'user', content: 'hi')],
              )
              .toList();

      final text = events.map((e) => e.contentDelta).join();
      expect(text, 'Hello there');
      expect(events.last.done, isTrue);
    });

    test('separates reasoning deltas from content deltas', () async {
      final service = serviceWith((request, bodyStream) async {
        final sse = _sse(<String>[
          '{"choices":[{"index":0,"delta":{"reasoning_content":"thinking"}}]}',
          '{"choices":[{"index":0,"delta":{"content":"answer"},"finish_reason":"stop"}]}',
        ]);
        return http.StreamedResponse(
          Stream<List<int>>.value(utf8.encode(sse)),
          200,
        );
      });
      addTearDown(service.dispose);

      final events =
          await service
              .stream(
                modelId: 'zai-org/GLM-5.3-Flash',
                history: const <AiTurn>[AiTurn(role: 'user', content: 'hi')],
              )
              .toList();

      expect(events.map((e) => e.reasoningDelta).join(), 'thinking');
      expect(events.map((e) => e.contentDelta).join(), 'answer');
    });

    test('sends stream: true and keeps the history in order', () async {
      String? body;
      String? auth;
      final service = serviceWith((request, bodyStream) async {
        body = request is http.Request ? request.body : null;
        auth = request.headers['Authorization'];
        return http.StreamedResponse(
          Stream<List<int>>.value(utf8.encode('data: [DONE]\n\n')),
          200,
        );
      });
      addTearDown(service.dispose);

      await service
          .stream(
            modelId: 'deepseek-ai/DeepSeek-V4.1-Flash',
            history: const <AiTurn>[
              AiTurn(role: 'user', content: 'one'),
              AiTurn(role: 'assistant', content: 'two'),
              AiTurn(role: 'user', content: 'three'),
            ],
            maxTokens: 256,
          )
          .toList();

      final decoded = jsonDecode(body!) as Map<String, dynamic>;
      expect(decoded['stream'], isTrue);
      expect(decoded['max_tokens'], 256);
      final messages = decoded['messages'] as List<dynamic>;
      expect(messages.map((m) => (m as Map)['content']), <String>[
        'one',
        'two',
        'three',
      ]);
      expect(auth, 'Bearer test-key');
    });

    test('maps an error status before any delta is emitted', () async {
      final service = serviceWith((request, bodyStream) async {
        return http.StreamedResponse(
          Stream<List<int>>.value(utf8.encode('{"error":{"message":"boom"}}')),
          429,
        );
      });
      addTearDown(service.dispose);

      await expectLater(
        service.stream(
          modelId: 'deepseek-ai/DeepSeek-V4.1-Flash',
          history: const <AiTurn>[AiTurn(role: 'user', content: 'hi')],
        ),
        emitsError(
          isA<AiException>().having(
            (e) => e.type,
            'type',
            AiErrorType.rateLimited,
          ),
        ),
      );
    });

    test('refuses to stream without a key, before any request', () async {
      var calls = 0;
      final service = serviceWith(apiKey: '', (request, bodyStream) async {
        calls++;
        return http.StreamedResponse(const Stream<List<int>>.empty(), 200);
      });
      addTearDown(service.dispose);

      await expectLater(
        service.stream(
          modelId: 'deepseek-ai/DeepSeek-V4.1-Flash',
          history: const <AiTurn>[AiTurn(role: 'user', content: 'hi')],
        ),
        emitsError(
          isA<AiException>().having(
            (e) => e.type,
            'type',
            AiErrorType.notConfigured,
          ),
        ),
      );
      expect(calls, 0);
    });

    test('ignores keep-alives and incomplete frames', () async {
      final service = serviceWith((request, bodyStream) async {
        const sse =
            'data: \n\n'
            'data: not-json\n\n'
            'data: {"choices":[]}\n\n'
            'data: {"choices":[{"index":0,"delta":{"content":"ok"}}]}\n\n'
            'data: [DONE]\n\n';
        return http.StreamedResponse(
          Stream<List<int>>.value(utf8.encode(sse)),
          200,
        );
      });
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

    test('cancelling the subscription cancels the HTTP body read', () async {
      final Completer<void> bodyListening = Completer<void>();
      final body = StreamController<List<int>>(
        onListen: () {
          if (!bodyListening.isCompleted) bodyListening.complete();
        },
      );
      addTearDown(body.close);
      final service = serviceWith((request, bodyStream) async {
        return http.StreamedResponse(body.stream, 200);
      });
      addTearDown(service.dispose);

      final events = <AiStreamEvent>[];
      final firstEvent = Completer<AiStreamEvent>();
      final subscription = service
          .stream(
            modelId: 'deepseek-ai/DeepSeek-V4.1-Flash',
            history: const <AiTurn>[AiTurn(role: 'user', content: 'hi')],
          )
          .listen((AiStreamEvent event) {
            events.add(event);
            if (!firstEvent.isCompleted) firstEvent.complete(event);
          });

      // `run()` attaches to the body after the async `send()` resolves.
      await bodyListening.future;
      expect(body.hasListener, isTrue, reason: 'the body must be streaming');

      body.add(
        utf8.encode(
          'data: {"choices":[{"index":0,"delta":{"content":"Hi"}}]}\n\n',
        ),
      );
      final AiStreamEvent event = await firstEvent.future;
      expect(event.contentDelta, 'Hi');
      expect(events.single.contentDelta, 'Hi');

      // The cancel future only completes after onCancel, which decrements
      // _inFlight and cancels the body subscription.
      await subscription.cancel();

      expect(
        body.hasListener,
        isFalse,
        reason: 'cancelling the chat stream must close the HTTP body',
      );
    });
  });

  group('ChatNotifier streaming', () {
    test('grows one bubble instead of appending a message per chunk', () async {
      final fake = FakeAiService(
        streamChunks: const <AiStreamEvent>[
          AiStreamEvent(contentDelta: 'Hel'),
          AiStreamEvent(contentDelta: 'lo'),
          AiStreamEvent(contentDelta: ' there'),
          AiStreamEvent(done: true, finishReason: 'stop'),
        ],
      );
      final container = await buildChatContainer(fake: fake);

      await container.read(chatProvider.notifier).send('hi');

      final messages = container.read(chatProvider).messages;
      expect(messages, hasLength(2), reason: 'one user turn, one answer');
      expect(messages.last.text, 'Hello there');
      expect(container.read(chatProvider).isSending, isFalse);

      // Persisted once, with the final text.
      final saved =
          PrefsConversationStore(
            container.read(sharedPreferencesProvider),
          ).loadAll();
      expect(saved.first.messages.last.text, 'Hello there');
    });

    test('collects reasoning deltas into the bubble', () async {
      final fake = FakeAiService(
        streamChunks: const <AiStreamEvent>[
          AiStreamEvent(reasoningDelta: 'step one. '),
          AiStreamEvent(reasoningDelta: 'step two.'),
          AiStreamEvent(contentDelta: 'done'),
          AiStreamEvent(done: true),
        ],
      );
      final container = await buildChatContainer(fake: fake);

      await container.read(chatProvider.notifier).send('hi');

      final answer = container.read(chatProvider).messages.last;
      expect(answer.text, 'done');
      expect(answer.reasoning, 'step one. step two.');
    });

    test(
      'reasoning-only output becomes the budget error, not an empty bubble',
      () async {
        final fake = FakeAiService(
          streamChunks: const <AiStreamEvent>[
            AiStreamEvent(reasoningDelta: 'lots of thinking'),
            AiStreamEvent(done: true, finishReason: 'length'),
          ],
        );
        final container = await buildChatContainer(fake: fake);

        await container.read(chatProvider.notifier).send('hi');

        final answer = container.read(chatProvider).messages.last;
        expect(answer.isError, isTrue);
        expect(answer.errorCode, ChatErrorCode.reasoningBudget);
        expect(container.read(chatProvider).isSending, isFalse);
      },
    );

    test(
      'an empty stream is reported, not rendered as a blank bubble',
      () async {
        final fake = FakeAiService(
          streamChunks: const <AiStreamEvent>[AiStreamEvent(done: true)],
        );
        final container = await buildChatContainer(fake: fake);

        await container.read(chatProvider.notifier).send('hi');

        final answer = container.read(chatProvider).messages.last;
        expect(answer.isError, isTrue);
        expect(answer.errorCode, ChatErrorCode.unknown);
      },
    );
  });

  test('the default stream() wraps complete() so fakes stay simple', () async {
    final fake = FakeAiService();
    final events =
        await fake
            .stream(
              modelId: AiModel.defaultId,
              history: const <AiTurn>[AiTurn(role: 'user', content: 'hi')],
            )
            .toList();

    expect(events, hasLength(1));
    expect(events.single.contentDelta, FakeAiService.defaultReplyContent);
    expect(events.single.done, isTrue);
    expect(fake.calls, hasLength(1));
  });
}

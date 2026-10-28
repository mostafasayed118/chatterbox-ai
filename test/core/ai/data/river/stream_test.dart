import 'dart:async';
import 'dart:convert';

import 'package:chat_ai_app/core/ai/domain/ai_service.dart';
import 'package:chat_ai_app/core/ai/domain/api_config.dart';
import 'package:chat_ai_app/core/ai/data/river/river_ai_service.dart';
import 'package:chat_ai_app/core/ai/data/river/sse_protocol.dart';
import 'package:chat_ai_app/core/ai/data/river/sse_pump.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'river_test_support.dart';

void main() {
  RiverAiService serviceServing(String sse) {
    return RiverAiService(
      config: riverConfig,
      httpClient: MockClient.streaming((request, bodyStream) async {
        return http.StreamedResponse(
          Stream<List<int>>.value(utf8.encode(sse)),
          200,
        );
      }),
    );
  }

  group('streamed errors', () {
    test('a streamed non-200 body keeps its non-ASCII detail', () async {
      final RiverAiService service = RiverAiService(
        config: riverConfig,
        httpClient: MockClient.streaming((request, bodyStream) async {
          return http.StreamedResponse(
            Stream<List<int>>.value(
              utf8.encode(errorPayload('الرصيد غير كافٍ 🔒')),
            ),
            401,
          );
        }),
      );
      addTearDown(service.dispose);

      await expectLater(
        service.stream(modelId: 'zai-org/GLM-5.3-Flash', history: riverHistory),
        emitsError(
          isA<AiException>()
              .having(
                (AiException error) => error.type,
                'type',
                AiErrorType.unauthorized,
              )
              .having(
                (AiException error) => error.message,
                'message',
                'الرصيد غير كافٍ 🔒',
              ),
        ),
      );
    });

    test('a url with credentials fails closed on the stream path', () async {
      final RiverAiService service = RiverAiService(
        config: const ApiConfig(
          baseUrl: 'https://user@api.river.ai/v1',
          apiKey: 'test-key',
        ),
        httpClient: MockClient.streaming((request, bodyStream) async {
          fail('the network must not be touched');
        }),
      );
      addTearDown(service.dispose);

      await expectLater(
        service.stream(modelId: 'zai-org/GLM-5.3-Flash', history: riverHistory),
        emitsError(
          isA<AiException>().having(
            (AiException error) => error.type,
            'type',
            AiErrorType.notConfigured,
          ),
        ),
      );
    });
  });

  group('untrusted provider fields', () {
    test('a non-string finish_reason is ignored instead of throwing', () async {
      final RiverAiService service = serviceServing(
        'data: {"choices":[{"delta":{"content":"hi"},"finish_reason":0}]}\n\n'
        'data: [DONE]\n\n',
      );
      addTearDown(service.dispose);

      final List<AiStreamEvent> events = await service
          .stream(modelId: 'zai-org/GLM-5.3-Flash', history: riverHistory)
          .toList()
          .timeout(const Duration(seconds: 5));

      expect(events.first.contentDelta, 'hi');
      expect(events.first.finishReason, isNull);
      expect(events.last.done, isTrue);
    });

    test('a non-string content is treated as empty', () async {
      final RiverAiService service = serviceServing(
        'data: {"choices":[{"delta":{"content":{}}}]}\n\n'
        'data: [DONE]\n\n',
      );
      addTearDown(service.dispose);

      final List<AiStreamEvent> events = await service
          .stream(modelId: 'zai-org/GLM-5.3-Flash', history: riverHistory)
          .toList()
          .timeout(const Duration(seconds: 5));

      expect(events.first.contentDelta, isEmpty);
      expect(events.last.done, isTrue);
    });

    test('a non-string stream error message is sanitized away', () async {
      final RiverAiService service = serviceServing(
        'data: {"error":{"message":123}}\n\n',
      );
      addTearDown(service.dispose);

      final Future<List<AiStreamEvent>> collected = service
          .stream(modelId: 'zai-org/GLM-5.3-Flash', history: riverHistory)
          .toList()
          .timeout(const Duration(seconds: 5));

      await expectLater(
        collected,
        throwsA(
          isA<AiException>()
              .having((AiException e) => e.type, 'type', AiErrorType.server)
              .having(
                (AiException e) => e.message,
                'message',
                'The provider reported an error.',
              ),
        ),
      );
    });
  });

  group('streamed size caps', () {
    test('a stream above the character cap fails the turn', () async {
      final String frame = jsonEncode(<String, Object?>{
        'choices': <Object?>[
          <String, Object?>{
            'delta': <String, Object?>{
              'content': 'a' * (SseProtocol.maxResponseChars + 1),
            },
          },
        ],
      });
      final RiverAiService service = RiverAiService(
        config: riverConfig,
        httpClient: MockClient.streaming((request, bodyStream) async {
          return http.StreamedResponse(
            Stream<List<int>>.value(utf8.encode('data: $frame\n\n')),
            200,
          );
        }),
      );
      addTearDown(service.dispose);

      final Future<List<AiStreamEvent>> collected = service
          .stream(modelId: 'zai-org/GLM-5.3-Flash', history: riverHistory)
          .toList()
          .timeout(const Duration(seconds: 10));

      await expectLater(
        collected,
        throwsA(
          isA<AiException>()
              .having((AiException e) => e.type, 'type', AiErrorType.server)
              .having(
                (AiException e) => e.message,
                'message',
                'The provider response was too large.',
              ),
        ),
      );
    });

    test('an endless streamed line is cut off by the byte cap', () async {
      final RiverAiService service = RiverAiService(
        config: riverConfig,
        httpClient: MockClient.streaming((request, bodyStream) async {
          return http.StreamedResponse(endlessDataLine(), 200);
        }),
      );
      addTearDown(service.dispose);

      final Future<List<AiStreamEvent>> collected = service
          .stream(modelId: 'zai-org/GLM-5.3-Flash', history: riverHistory)
          .toList()
          .timeout(const Duration(seconds: 10));

      await expectLater(
        collected,
        throwsA(
          isA<AiException>()
              .having((AiException e) => e.type, 'type', AiErrorType.server)
              .having(
                (AiException e) => e.message,
                'message',
                'The provider response was too large.',
              ),
        ),
      );
    });
  });

  group('terminal signalling', () {
    test('a body that ends without [DONE] is reported as truncated', () async {
      final RiverAiService service = serviceServing(
        'data: {"choices":[{"delta":{"content":"cut"}}]}\n\n',
      );
      addTearDown(service.dispose);

      final List<AiStreamEvent> events = await service
          .stream(modelId: 'zai-org/GLM-5.3-Flash', history: riverHistory)
          .toList()
          .timeout(const Duration(seconds: 5));

      expect(events.map((AiStreamEvent e) => e.contentDelta).join(), 'cut');
      expect(events.last.done, isTrue);
      expect(
        events.last.truncated,
        isTrue,
        reason: 'a stream with no terminal frame was cut off',
      );
    });

    test('a [DONE] terminal frame is not flagged as truncated', () async {
      final RiverAiService service = serviceServing(
        'data: {"choices":[{"delta":{"content":"whole"}}]}\n\n'
        'data: [DONE]\n\n',
      );
      addTearDown(service.dispose);

      final List<AiStreamEvent> events = await service
          .stream(modelId: 'zai-org/GLM-5.3-Flash', history: riverHistory)
          .toList()
          .timeout(const Duration(seconds: 5));

      expect(events.last.done, isTrue);
      expect(events.last.truncated, isFalse);
    });

    test('a stop finish without [DONE] is a complete answer', () async {
      final RiverAiService service = serviceServing(
        'data: {"choices":[{"delta":{"content":"whole"},'
        '"finish_reason":"stop"}]}\n\n',
      );
      addTearDown(service.dispose);

      final List<AiStreamEvent> events = await service
          .stream(modelId: 'zai-org/GLM-5.3-Flash', history: riverHistory)
          .toList()
          .timeout(const Duration(seconds: 5));

      expect(events.last.done, isTrue);
      expect(events.first.finishReason, 'stop');
      expect(
        events.last.truncated,
        isFalse,
        reason: 'a provider finish_reason proves the answer completed',
      );
    });

    test(
      'a finish-only stop chunk without a delta completes the answer',
      () async {
        final RiverAiService service = serviceServing(
          'data: {"choices":[{"finish_reason":"stop"}]}\n\n',
        );
        addTearDown(service.dispose);

        final List<AiStreamEvent> events = await service
            .stream(modelId: 'zai-org/GLM-5.3-Flash', history: riverHistory)
            .toList()
            .timeout(const Duration(seconds: 5));

        expect(events.last.done, isTrue);
        expect(events.first.finishReason, 'stop');
        expect(
          events.last.truncated,
          isFalse,
          reason: 'a provider finish_reason proves the answer completed',
        );
      },
    );

    test('a finish-only length chunk without a delta reports length', () async {
      final RiverAiService service = serviceServing(
        'data: {"choices":[{"finish_reason":"length"}]}\n\n',
      );
      addTearDown(service.dispose);

      final List<AiStreamEvent> events = await service
          .stream(modelId: 'zai-org/GLM-5.3-Flash', history: riverHistory)
          .toList()
          .timeout(const Duration(seconds: 5));

      expect(events.last.done, isTrue);
      expect(events.first.finishReason, 'length');
      expect(
        events.last.truncated,
        isFalse,
        reason: 'the runner owns the length truncation signal',
      );
    });

    test('a length finish without [DONE] is not flagged by the pump', () async {
      final RiverAiService service = serviceServing(
        'data: {"choices":[{"delta":{"content":"cut"},'
        '"finish_reason":"length"}]}\n\n',
      );
      addTearDown(service.dispose);

      final List<AiStreamEvent> events = await service
          .stream(modelId: 'zai-org/GLM-5.3-Flash', history: riverHistory)
          .toList()
          .timeout(const Duration(seconds: 5));

      expect(events.last.done, isTrue);
      expect(events.first.finishReason, 'length');
      expect(
        events.last.truncated,
        isFalse,
        reason: 'the runner owns the length truncation signal',
      );
    });
  });

  group('connect timeout', () {
    test('a connect timeout aborts the in-flight request', () async {
      final Completer<http.StreamedResponse> headers =
          Completer<http.StreamedResponse>();
      var abortedBeforeDone = false;
      var abortedAtDone = false;
      Object? failure;
      final Completer<void> done = Completer<void>();
      final SsePump pump = SsePump(
        client: MockClient.streaming((request, bodyStream) => headers.future),
        timeout: const Duration(milliseconds: 40),
        newRequest: (Future<void> abort) {
          abort.then((_) => abortedBeforeDone = true);
          return http.AbortableRequest(
            'POST',
            Uri.parse('https://api.river.ai/v1/chat/completions'),
            abortTrigger: abort,
          );
        },
        onBegin: () {},
        onEnd: () {},
      );

      pump.start().listen(
        (_) {},
        onError: (Object error) => failure = error,
        onDone: () {
          // onDone runs before the controller's onCancel, which would also
          // complete the trigger; only the timeout path can set it this early.
          abortedAtDone = abortedBeforeDone;
          done.complete();
        },
      );
      await done.future.timeout(const Duration(seconds: 5));

      expect(failure, isA<AiException>());
      expect(
        abortedAtDone,
        isTrue,
        reason: 'a connect timeout must abort the request on the wire',
      );
      headers.complete(
        http.StreamedResponse(const Stream<List<int>>.empty(), 200),
      );
      await pumpEventQueue();
    });
  });

  group('cancellation before the headers', () {
    test('the in-flight send is aborted without closing the client', () async {
      final Completer<http.StreamedResponse> headers =
          Completer<http.StreamedResponse>();
      http.BaseRequest? captured;
      final RiverAiService service = RiverAiService(
        config: riverConfig,
        httpClient: MockClient.streaming((request, bodyStream) {
          captured = request;
          return headers.future;
        }),
      );
      addTearDown(service.dispose);

      final StreamSubscription<AiStreamEvent> subscription = service
          .stream(modelId: 'zai-org/GLM-5.3-Flash', history: riverHistory)
          .listen(null, onError: (Object _) {});

      await pumpEventQueue();
      expect(captured, isNotNull, reason: 'the request must be on its way');
      await subscription.cancel();

      expect(
        captured,
        isA<http.AbortableRequest>(),
        reason: 'the pump must hand the library a cancellable request',
      );
      await (captured! as http.AbortableRequest).abortTrigger!.timeout(
        const Duration(seconds: 1),
      );

      headers.complete(
        http.StreamedResponse(const Stream<List<int>>.empty(), 200),
      );
      await pumpEventQueue();
    });
  });

  group('streamed provider error codes', () {
    for (final (String code, AiErrorType expected) in <(String, AiErrorType)>[
      ('rate_limit_exceeded', AiErrorType.rateLimited),
      ('invalid_api_key', AiErrorType.unauthorized),
      ('invalid_request_error', AiErrorType.invalidRequest),
      ('server_error', AiErrorType.server),
    ]) {
      test('a streamed "$code" error maps to ${expected.name}', () async {
        final RiverAiService service = serviceServing(
          'data: {"error":{"message":"provider said no","code":"$code"}}\n\n',
        );
        addTearDown(service.dispose);

        await expectLater(
          service
              .stream(modelId: 'zai-org/GLM-5.3-Flash', history: riverHistory)
              .toList()
              .timeout(const Duration(seconds: 5)),
          throwsA(
            isA<AiException>()
                .having((AiException e) => e.type, 'type', expected)
                .having(
                  (AiException e) => e.message,
                  'message',
                  'provider said no',
                ),
          ),
        );
      });
    }
  });
}

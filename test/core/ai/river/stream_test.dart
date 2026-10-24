import 'dart:convert';

import 'package:chat_ai_app/core/ai/ai_service.dart';
import 'package:chat_ai_app/core/ai/api_config.dart';
import 'package:chat_ai_app/core/ai/river_ai_service.dart';
import 'package:chat_ai_app/core/ai/sse_protocol.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'river_test_support.dart';

void main() {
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
}

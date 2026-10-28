import 'dart:convert';

import 'package:chat_ai_app/core/ai/domain/ai_service.dart';
import 'package:chat_ai_app/core/ai/data/river/river_ai_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'river_test_support.dart';

void main() {
  group('complete', () {
    test('parses the assistant answer, the reasoning and the usage', () async {
      final RiverAiService service = RiverAiService(
        config: riverConfig,
        httpClient: MockClient((_) async => http.Response(chatPayload, 200)),
      );
      addTearDown(service.dispose);

      final AiReply reply = await service.complete(
        modelId: 'zai-org/GLM-5.3-Flash',
        history: riverHistory,
      );

      expect(reply.content, 'Hello there, nice to meet you!');
      expect(reply.reasoning, 'The user has given me...');
      expect(reply.finishReason, 'stop');
      expect(reply.promptTokens, 19);
      expect(reply.completionTokens, 28);
    });

    test('sends the model, the ordered history and max_tokens', () async {
      http.Request? captured;
      final RiverAiService service = RiverAiService(
        config: riverConfig,
        httpClient: MockClient((http.Request request) async {
          captured = request;
          return http.Response(chatPayload, 200);
        }),
      );
      addTearDown(service.dispose);

      await service.complete(
        modelId: 'zai-org/GLM-5.3-Flash',
        history: riverHistory,
        maxTokens: 512,
      );

      expect(captured, isNotNull);
      expect(captured!.method, 'POST');
      expect(
        captured!.url.toString(),
        'https://api.river.ai/v1/chat/completions',
      );
      expect(captured!.headers['authorization'], 'Bearer test-key');

      final Map<String, Object?> body =
          jsonDecode(captured!.body) as Map<String, Object?>;
      expect(body['model'], 'zai-org/GLM-5.3-Flash');
      expect(body['max_tokens'], 512);

      final List<Object?> messages = body['messages']! as List<Object?>;
      expect(messages, hasLength(2));

      final Map<String, Object?> first = messages[0]! as Map<String, Object?>;
      final Map<String, Object?> second = messages[1]! as Map<String, Object?>;
      expect(first['role'], 'user');
      expect(first['content'], 'Hi');
      expect(second['role'], 'assistant');
      expect(second['content'], 'Hello!');
    });

    test('defaults max_tokens to 1024', () async {
      http.Request? captured;
      final RiverAiService service = RiverAiService(
        config: riverConfig,
        httpClient: MockClient((http.Request request) async {
          captured = request;
          return http.Response(chatPayload, 200);
        }),
      );
      addTearDown(service.dispose);

      await service.complete(
        modelId: 'zai-org/GLM-5.3-Flash',
        history: riverHistory,
      );

      final Map<String, Object?> body =
          jsonDecode(captured!.body) as Map<String, Object?>;
      expect(body['max_tokens'], 1024);
    });

    test('reports a reasoning model that exhausted its budget', () async {
      final RiverAiService service = RiverAiService(
        config: riverConfig,
        httpClient: MockClient(
          (_) async => http.Response(budgetExhaustedPayload, 200),
        ),
      );
      addTearDown(service.dispose);

      final AiReply reply = await service.complete(
        modelId: 'zai-org/GLM-5.3-Flash',
        history: riverHistory,
      );

      expect(reply.content, isEmpty);
      expect(reply.reasoning, isNotEmpty);
      expect(reply.finishReason, 'length');
      expect(reply.promptTokens, 12);
      expect(reply.completionTokens, 128);
    });

    test('copes with a reply that carries no message object', () async {
      const String payload = '''
      {
        "choices": [
          {"index": 0, "finish_reason": "stop"}
        ]
      }
      ''';
      final RiverAiService service = RiverAiService(
        config: riverConfig,
        httpClient: MockClient((_) async => http.Response(payload, 200)),
      );
      addTearDown(service.dispose);

      final AiReply reply = await service.complete(
        modelId: 'zai-org/GLM-5.3-Flash',
        history: riverHistory,
      );

      expect(reply.content, isEmpty);
      expect(reply.reasoning, isNull);
      expect(reply.finishReason, 'stop');
      expect(reply.promptTokens, isNull);
      expect(reply.completionTokens, isNull);
    });
  });

  group('malformed completion bodies', () {
    test('maps a malformed completion body to unknown', () async {
      final RiverAiService service = RiverAiService(
        config: riverConfig,
        httpClient: MockClient((_) async => http.Response('not-json', 200)),
      );
      addTearDown(service.dispose);

      final AiException error = await expectAiException(
        () => service.complete(
          modelId: 'zai-org/GLM-5.3-Flash',
          history: riverHistory,
        ),
      );

      expect(error.type, AiErrorType.unknown);
    });

    test('maps an empty choices list to unknown', () async {
      final RiverAiService service = RiverAiService(
        config: riverConfig,
        httpClient: MockClient(
          (_) async => http.Response('{"choices":[]}', 200),
        ),
      );
      addTearDown(service.dispose);

      final AiException error = await expectAiException(
        () => service.complete(
          modelId: 'zai-org/GLM-5.3-Flash',
          history: riverHistory,
        ),
      );

      expect(error.type, AiErrorType.unknown);
      expect(error.message, contains('no choices'));
    });
  });

  group('non-ASCII completion errors', () {
    test('complete keeps an emoji 429 detail', () async {
      final RiverAiService service = RiverAiService(
        config: riverConfig,
        httpClient: MockClient(
          (_) async => utf8ErrorResponse(429, 'Too many requests 🚦'),
        ),
      );
      addTearDown(service.dispose);

      final AiException error = await expectAiException(
        () => service.complete(
          modelId: 'zai-org/GLM-5.3-Flash',
          history: riverHistory,
        ),
      );

      expect(error.type, AiErrorType.rateLimited);
      expect(error.message, 'Too many requests 🚦');
    });
  });

  group('untrusted completion fields', () {
    test(
      'a non-string completion error message falls back to the status',
      () async {
        final RiverAiService service = RiverAiService(
          config: riverConfig,
          httpClient: MockClient(
            (_) async => http.Response('{"error":{"message":123}}', 400),
          ),
        );
        addTearDown(service.dispose);

        final AiException error = await expectAiException(
          () => service.listModels(),
        );

        expect(error.message, 'The provider returned HTTP 400.');
      },
    );
  });

  group('error message sanitizing', () {
    test('strips control characters and collapses whitespace', () async {
      final RiverAiService service = RiverAiService(
        config: riverConfig,
        httpClient: MockClient(
          (_) async =>
              errorResponse(400, 'bad\u0000\u0001  request\n\n rejected\u007f'),
        ),
      );
      addTearDown(service.dispose);

      final AiException error = await expectAiException(
        () => service.listModels(),
      );

      expect(error.message, 'bad request rejected');
    });

    test('caps a provider message at 500 characters', () async {
      final RiverAiService service = RiverAiService(
        config: riverConfig,
        httpClient: MockClient((_) async => errorResponse(500, 'x' * 2000)),
      );
      addTearDown(service.dispose);

      final AiException error = await expectAiException(
        () => service.listModels(),
      );

      expect(error.message.length, lessThanOrEqualTo(500));
      expect(error.message.endsWith('…'), isTrue);
    });
  });

  group('completion size caps', () {
    test('a completion body above the byte cap is rejected', () async {
      final RiverAiService service = RiverAiService(
        config: riverConfig,
        httpClient: MockClient(
          (_) async =>
              http.Response('x' * (RiverAiService.maxResponseBytes + 1), 200),
        ),
      );
      addTearDown(service.dispose);

      final AiException error = await expectAiException(
        () => service.complete(
          modelId: 'zai-org/GLM-5.3-Flash',
          history: riverHistory,
        ),
      );

      expect(error.type, AiErrorType.server);
      expect(error.message, 'The provider response was too large.');
    });

    test('an endless completion body is cancelled at the byte cap', () async {
      var cancelled = false;
      var chunks = 0;
      final RiverAiService service = RiverAiService(
        config: riverConfig,
        httpClient: MockClient.streaming((request, bodyStream) async {
          return http.StreamedResponse(
            endlessResponseBody(
              onChunk: () => chunks++,
              onCancel: () => cancelled = true,
            ),
            200,
          );
        }),
      );
      addTearDown(service.dispose);

      final AiException error = await expectAiException(
        () => service.complete(
          modelId: 'zai-org/GLM-5.3-Flash',
          history: riverHistory,
        ),
      );

      expect(error.type, AiErrorType.server);
      expect(error.message, 'The provider response was too large.');
      expect(cancelled, isTrue);
      expect(chunks, lessThan(20));
    });
  });
}

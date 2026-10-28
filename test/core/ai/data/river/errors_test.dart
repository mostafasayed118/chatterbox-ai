import 'dart:async';

import 'package:chat_ai_app/core/ai/domain/ai_service.dart';
import 'package:chat_ai_app/core/ai/domain/api_config.dart';
import 'package:chat_ai_app/core/ai/data/river/river_ai_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'river_test_support.dart';

void main() {
  group('error mapping', () {
    for (final (int status, AiErrorType expected) in statusCases) {
      test('complete maps HTTP $status to ${expected.name}', () async {
        final RiverAiService service = RiverAiService(
          config: riverConfig,
          httpClient: MockClient(
            (_) async => errorResponse(status, 'request rejected'),
          ),
        );
        addTearDown(service.dispose);

        final AiException error = await expectAiException(
          () => service.complete(
            modelId: 'zai-org/GLM-5.3-Flash',
            history: riverHistory,
          ),
        );

        expect(error.type, expected);
        expect(error.message, 'request rejected');
      });

      test('listModels maps HTTP $status to ${expected.name}', () async {
        final RiverAiService service = RiverAiService(
          config: riverConfig,
          httpClient: MockClient(
            (_) async => errorResponse(status, 'request rejected'),
          ),
        );
        addTearDown(service.dispose);

        final AiException error = await expectAiException(
          () => service.listModels(),
        );

        expect(error.type, expected);
        expect(error.message, 'request rejected');
      });
    }

    test('maps HTTP 404 to invalidRequest', () async {
      final RiverAiService service = RiverAiService(
        config: riverConfig,
        httpClient: MockClient(
          (_) async => errorResponse(404, 'no such model'),
        ),
      );
      addTearDown(service.dispose);

      final AiException error = await expectAiException(
        () => service.complete(modelId: 'nope', history: riverHistory),
      );

      expect(error.type, AiErrorType.invalidRequest);
      expect(error.message, 'no such model');
    });

    test('maps HTTP 503 to server', () async {
      final RiverAiService service = RiverAiService(
        config: riverConfig,
        httpClient: MockClient(
          (_) async => errorResponse(503, 'upstream unavailable'),
        ),
      );
      addTearDown(service.dispose);

      final AiException error = await expectAiException(
        () => service.listModels(),
      );

      expect(error.type, AiErrorType.server);
      expect(error.message, 'upstream unavailable');
    });

    test('maps an unmapped HTTP status to invalidRequest', () async {
      final RiverAiService service = RiverAiService(
        config: riverConfig,
        httpClient: MockClient(
          (_) async => errorResponse(418, 'I am a teapot'),
        ),
      );
      addTearDown(service.dispose);

      final AiException error = await expectAiException(
        () => service.listModels(),
      );

      expect(error.type, AiErrorType.invalidRequest);
      expect(error.message, 'I am a teapot');
    });

    test('maps HTTP 408 to network', () async {
      final RiverAiService service = RiverAiService(
        config: riverConfig,
        httpClient: MockClient(
          (_) async => errorResponse(408, 'request timeout'),
        ),
      );
      addTearDown(service.dispose);

      final AiException error = await expectAiException(
        () => service.listModels(),
      );

      expect(error.type, AiErrorType.network);
      expect(error.message, 'request timeout');
    });

    test(
      'falls back to a generic message when the body has no detail',
      () async {
        final RiverAiService service = RiverAiService(
          config: riverConfig,
          httpClient: MockClient(
            (_) async => http.Response('gateway blew up', 502),
          ),
        );
        addTearDown(service.dispose);

        final AiException error = await expectAiException(
          () => service.listModels(),
        );

        expect(error.type, AiErrorType.server);
        expect(error.message, 'The provider returned HTTP 502.');
      },
    );
  });

  group('non-ASCII provider errors', () {
    test('listModels keeps an Arabic 401 detail', () async {
      final RiverAiService service = RiverAiService(
        config: riverConfig,
        httpClient: MockClient(
          (_) async => utf8ErrorResponse(401, 'غير مصرح: المفتاح منتهي'),
        ),
      );
      addTearDown(service.dispose);

      final AiException error = await expectAiException(
        () => service.listModels(),
      );

      expect(error.type, AiErrorType.unauthorized);
      expect(error.message, 'غير مصرح: المفتاح منتهي');
    });
  });

  group('missing api key', () {
    test('refuses both calls and never touches the network', () async {
      var calls = 0;
      final RiverAiService service = RiverAiService(
        config: riverConfigWithoutKey,
        httpClient: MockClient((_) async {
          calls++;
          return http.Response('{}', 200);
        }),
      );
      addTearDown(service.dispose);

      final AiException listError = await expectAiException(
        () => service.listModels(),
      );
      expect(listError.type, AiErrorType.notConfigured);
      expect(listError.message, isNotEmpty);

      final AiException completeError = await expectAiException(
        () => service.complete(
          modelId: 'zai-org/GLM-5.3-Flash',
          history: riverHistory,
        ),
      );
      expect(completeError.type, AiErrorType.notConfigured);

      expect(
        calls,
        0,
        reason: 'the key check must happen before the request is sent',
      );
    });

    test('treats a whitespace-only key as missing', () async {
      var calls = 0;
      final RiverAiService service = RiverAiService(
        config: const ApiConfig(
          baseUrl: 'https://api.river.ai/v1',
          apiKey: '   ',
        ),
        httpClient: MockClient((_) async {
          calls++;
          return http.Response('{}', 200);
        }),
      );
      addTearDown(service.dispose);

      final AiException error = await expectAiException(
        () => service.listModels(),
      );

      expect(error.type, AiErrorType.notConfigured);
      expect(calls, 0);
    });
  });

  group('base url policy', () {
    test('an insecure configured url fails closed without a request', () async {
      var calls = 0;
      final RiverAiService service = RiverAiService(
        config: const ApiConfig(
          baseUrl: 'http://evil.example/v1',
          apiKey: 'test-key',
        ),
        httpClient: MockClient((_) async {
          calls++;
          return http.Response('{}', 200);
        }),
      );
      addTearDown(service.dispose);

      final AiException listError = await expectAiException(
        () => service.listModels(),
      );
      expect(listError.type, AiErrorType.notConfigured);

      final AiException completeError = await expectAiException(
        () => service.complete(
          modelId: 'zai-org/GLM-5.3-Flash',
          history: riverHistory,
        ),
      );
      expect(completeError.type, AiErrorType.notConfigured);

      expect(calls, 0, reason: 'the key must never be sent to a rejected host');
    });

    test('accepts the documented loopback development url', () async {
      http.Request? captured;
      final RiverAiService service = RiverAiService(
        config: const ApiConfig(
          baseUrl: 'http://127.0.0.1:8080/v1',
          apiKey: 'test-key',
        ),
        httpClient: MockClient((http.Request request) async {
          captured = request;
          return http.Response(knownModelsPayload, 200);
        }),
      );
      addTearDown(service.dispose);

      await service.listModels();

      expect(captured!.url.toString(), 'http://127.0.0.1:8080/v1/models');
    });

    test('normalizes a trailing slash once', () async {
      http.Request? captured;
      final RiverAiService service = RiverAiService(
        config: const ApiConfig(
          baseUrl: 'https://api.river.ai/v1///',
          apiKey: 'test-key',
        ),
        httpClient: MockClient((http.Request request) async {
          captured = request;
          return http.Response(knownModelsPayload, 200);
        }),
      );
      addTearDown(service.dispose);

      await service.listModels();

      expect(captured!.url.toString(), 'https://api.river.ai/v1/models');
    });
  });

  group('transport failures', () {
    test('maps an http.ClientException to network', () async {
      final RiverAiService service = RiverAiService(
        config: riverConfig,
        httpClient: MockClient((_) async {
          throw http.ClientException('boom');
        }),
      );
      addTearDown(service.dispose);

      final AiException error = await expectAiException(
        () => service.listModels(),
      );

      expect(error.type, AiErrorType.network);
      expect(error.message, 'boom');
    });

    test('maps a TimeoutException to network', () async {
      final RiverAiService service = RiverAiService(
        config: riverConfig,
        httpClient: MockClient((_) async {
          throw TimeoutException('too slow');
        }),
      );
      addTearDown(service.dispose);

      final AiException error = await expectAiException(
        () => service.complete(
          modelId: 'zai-org/GLM-5.3-Flash',
          history: riverHistory,
        ),
      );

      expect(error.type, AiErrorType.network);
    });

    testWidgets('the built-in request timeout maps to network', (
      WidgetTester tester,
    ) async {
      final Completer<http.Response> never = Completer<http.Response>();
      final RiverAiService service = RiverAiService(
        config: riverConfig,
        httpClient: MockClient((_) => never.future),
      );
      addTearDown(service.dispose);

      Object? caught;
      final Future<void> call = service
          .complete(modelId: 'zai-org/GLM-5.3-Flash', history: riverHistory)
          .then<void>(
            (_) {},
            onError: (Object error, StackTrace stackTrace) {
              caught = error;
            },
          );

      await tester.pump(const Duration(seconds: 61));
      await call;

      expect(caught, isA<AiException>());
      expect((caught! as AiException).type, AiErrorType.network);
      expect(
        (caught! as AiException).message,
        contains('timed out'),
        reason: 'the built-in 60s timeout must be the source of the failure',
      );
    });
  });

  group('dispose', () {
    test('does not close a client it does not own', () {
      final ClosableClient client = ClosableClient(
        (_) async => http.Response('{}', 200),
      );
      final RiverAiService service = RiverAiService(
        config: riverConfig,
        httpClient: client,
      );
      addTearDown(service.dispose);

      service.dispose();

      expect(client.isClosed, isFalse);
    });
  });

  group('error body size cap', () {
    test('an oversized error body is not parsed', () async {
      final RiverAiService service = RiverAiService(
        config: riverConfig,
        httpClient: MockClient(
          (_) async =>
              http.Response('x' * (RiverAiService.maxErrorBodyBytes + 1), 400),
        ),
      );
      addTearDown(service.dispose);

      final AiException error = await expectAiException(
        () => service.listModels(),
      );

      expect(error.type, AiErrorType.invalidRequest);
      expect(error.message, 'The provider returned HTTP 400.');
    });

    test('a stalled error body times out and is cancelled', () async {
      var cancelled = false;
      final StreamController<List<int>> body = StreamController<List<int>>(
        onCancel: () => cancelled = true,
      );
      addTearDown(body.close);
      final RiverAiService service = RiverAiService(
        config: riverConfig,
        timeout: const Duration(milliseconds: 50),
        httpClient: MockClient.streaming(
          (request, bodyStream) async =>
              http.StreamedResponse(body.stream, 500),
        ),
      );
      addTearDown(service.dispose);

      final AiException error = await expectAiException(
        () => service.listModels(),
      );

      expect(error.type, AiErrorType.network);
      expect(
        cancelled,
        isTrue,
        reason: 'the stalled error-body subscription must be released',
      );
    });
  });
}

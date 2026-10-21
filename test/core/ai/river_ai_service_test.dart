import 'dart:async';
import 'dart:convert';

import 'package:chat_ai_app/core/ai/ai_model.dart';
import 'package:chat_ai_app/core/ai/ai_service.dart';
import 'package:chat_ai_app/core/ai/api_config.dart';
import 'package:chat_ai_app/core/ai/river_ai_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const ApiConfig _config = ApiConfig(
  baseUrl: 'https://api.river.ai/v1',
  apiKey: 'test-key',
);

const ApiConfig _configWithoutKey = ApiConfig(
  baseUrl: 'https://api.river.ai/v1',
  apiKey: '',
);

const List<AiTurn> _history = <AiTurn>[
  AiTurn(role: 'user', content: 'Hi'),
  AiTurn(role: 'assistant', content: 'Hello!'),
];

const String _knownModelsPayload = '''
{
  "object": "list",
  "data": [
    {
      "id": "deepseek-ai/DeepSeek-V4.1-Flash",
      "object": "model",
      "owned_by": "river"
    },
    {
      "id": "deepseek-ai/DeepSeek-V4.1-Flash-1017",
      "object": "model",
      "owned_by": "river"
    },
    {
      "id": "zai-org/GLM-5.3-Flash",
      "object": "model",
      "owned_by": "river"
    },
    {
      "id": "nvidia/NVIDIA-Nemotron-3.5-Super-VL-120B-A12B-NVFP4",
      "object": "model",
      "owned_by": "river"
    }
  ]
}
''';

const String _modelsWithUnknownPayload = '''
{
  "object": "list",
  "data": [
    {
      "id": "deepseek-ai/DeepSeek-V4.1-Flash",
      "object": "model",
      "owned_by": "river"
    },
    {
      "id": "deepseek-ai/DeepSeek-V4.1-Flash-1017",
      "object": "model",
      "owned_by": "river"
    },
    {
      "id": "zai-org/GLM-5.3-Flash",
      "object": "model",
      "owned_by": "river"
    },
    {
      "id": "nvidia/NVIDIA-Nemotron-3.5-Super-VL-120B-A12B-NVFP4",
      "object": "model",
      "owned_by": "river"
    },
    {
      "id": "some-vendor/Brand-New-Model",
      "object": "model",
      "owned_by": "river"
    }
  ]
}
''';

const String _chatPayload = '''
{
  "id": "chatcmpl-abc123",
  "object": "chat.completion",
  "model": "zai-org/GLM-5.3-Flash",
  "choices": [
    {
      "index": 0,
      "message": {
        "role": "assistant",
        "content": "Hello there, nice to meet you!",
        "reasoning_content": "The user has given me..."
      },
      "finish_reason": "stop"
    }
  ],
  "usage": {
    "prompt_tokens": 19,
    "completion_tokens": 28,
    "total_tokens": 47,
    "prompt_tokens_details": {"cached_tokens": 0},
    "completion_tokens_details": {"reasoning_tokens": 18}
  }
}
''';

const String _budgetExhaustedPayload = '''
{
  "id": "chatcmpl-def456",
  "object": "chat.completion",
  "model": "zai-org/GLM-5.3-Flash",
  "choices": [
    {
      "index": 0,
      "message": {
        "role": "assistant",
        "content": "",
        "reasoning_content": "Let me think about this some more..."
      },
      "finish_reason": "length"
    }
  ],
  "usage": {
    "prompt_tokens": 12,
    "completion_tokens": 128
  }
}
''';

const List<(int, AiErrorType)> _statusCases = <(int, AiErrorType)>[
  (401, AiErrorType.unauthorized),
  (403, AiErrorType.unauthorized),
  (429, AiErrorType.rateLimited),
  (400, AiErrorType.invalidRequest),
  (500, AiErrorType.server),
];

/// A [http.Client] that records whether [close] was called.
class _ClosableClient extends http.BaseClient {
  _ClosableClient(this._handler);

  final Future<http.Response> Function(http.BaseRequest request) _handler;

  bool isClosed = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final http.Response response = await _handler(request);
    return http.StreamedResponse(
      http.ByteStream.fromBytes(response.bodyBytes),
      response.statusCode,
      headers: response.headers,
    );
  }

  @override
  void close() {
    isClosed = true;
  }
}

http.Response _errorResponse(int status, String message) => http.Response(
  jsonEncode(<String, Object?>{
    'error': <String, Object?>{
      'message': message,
      'type': 'invalid_request_error',
      'code': null,
    },
  }),
  status,
);

Future<AiException> _expectAiException(Future<Object?> Function() call) async {
  try {
    await call();
  } on AiException catch (error) {
    return error;
  }
  fail('Expected the call to throw an AiException.');
}

void main() {
  group('listModels', () {
    test('returns one model per entry of the provider payload', () async {
      final RiverAiService service = RiverAiService(
        config: _config,
        httpClient: MockClient(
          (_) async => http.Response(_knownModelsPayload, 200),
        ),
      );

      final List<AiModel> models = await service.listModels();

      expect(models, hasLength(4));
      expect(models.map((AiModel model) => model.id), <String>[
        'deepseek-ai/DeepSeek-V4.1-Flash',
        'deepseek-ai/DeepSeek-V4.1-Flash-1017',
        'zai-org/GLM-5.3-Flash',
        'nvidia/NVIDIA-Nemotron-3.5-Super-VL-120B-A12B-NVFP4',
      ]);
    });

    test('applies the known metadata to the first model', () async {
      final RiverAiService service = RiverAiService(
        config: _config,
        httpClient: MockClient(
          (_) async => http.Response(_knownModelsPayload, 200),
        ),
      );

      final List<AiModel> models = await service.listModels();

      expect(models.first.displayName, 'DeepSeek V4.1 Flash');
      expect(models.first.label, 'DeepSeek V4.1 Flash');
      expect(models.first.supportsReasoning, isTrue);
      expect(models[2].displayName, 'GLM 5.3 Flash');
      expect(models[3].supportsVision, isTrue);
    });

    test('keeps an unknown model id usable', () async {
      final RiverAiService service = RiverAiService(
        config: _config,
        httpClient: MockClient(
          (_) async => http.Response(_modelsWithUnknownPayload, 200),
        ),
      );

      final List<AiModel> models = await service.listModels();

      expect(models, hasLength(5));
      final AiModel unknown = models.last;
      expect(unknown.id, 'some-vendor/Brand-New-Model');
      expect(unknown.label, 'some-vendor/Brand-New-Model');
      expect(unknown.supportsReasoning, isFalse);
      expect(unknown.supportsVision, isFalse);
    });

    test('skips entries without a usable id', () async {
      const String payload = '''
      {
        "data": [
          {"id": "zai-org/GLM-5.3-Flash"},
          {"id": ""},
          {"object": "model"},
          {"id": 42},
          "not-an-object"
        ]
      }
      ''';
      final RiverAiService service = RiverAiService(
        config: _config,
        httpClient: MockClient((_) async => http.Response(payload, 200)),
      );

      final List<AiModel> models = await service.listModels();

      expect(models, hasLength(1));
      expect(models.single.id, 'zai-org/GLM-5.3-Flash');
    });

    test('requests GET /models with the bearer token', () async {
      http.Request? captured;
      final RiverAiService service = RiverAiService(
        config: _config,
        httpClient: MockClient((http.Request request) async {
          captured = request;
          return http.Response(_knownModelsPayload, 200);
        }),
      );

      await service.listModels();

      expect(captured, isNotNull);
      expect(captured!.method, 'GET');
      expect(captured!.url.toString(), 'https://api.river.ai/v1/models');
      expect(captured!.headers['authorization'], 'Bearer test-key');
      expect(captured!.headers['content-type'], 'application/json');
    });
  });

  group('complete', () {
    test('parses the assistant answer, the reasoning and the usage', () async {
      final RiverAiService service = RiverAiService(
        config: _config,
        httpClient: MockClient((_) async => http.Response(_chatPayload, 200)),
      );

      final AiReply reply = await service.complete(
        modelId: 'zai-org/GLM-5.3-Flash',
        history: _history,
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
        config: _config,
        httpClient: MockClient((http.Request request) async {
          captured = request;
          return http.Response(_chatPayload, 200);
        }),
      );

      await service.complete(
        modelId: 'zai-org/GLM-5.3-Flash',
        history: _history,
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
        config: _config,
        httpClient: MockClient((http.Request request) async {
          captured = request;
          return http.Response(_chatPayload, 200);
        }),
      );

      await service.complete(
        modelId: 'zai-org/GLM-5.3-Flash',
        history: _history,
      );

      final Map<String, Object?> body =
          jsonDecode(captured!.body) as Map<String, Object?>;
      expect(body['max_tokens'], 1024);
    });

    test('reports a reasoning model that exhausted its budget', () async {
      final RiverAiService service = RiverAiService(
        config: _config,
        httpClient: MockClient(
          (_) async => http.Response(_budgetExhaustedPayload, 200),
        ),
      );

      final AiReply reply = await service.complete(
        modelId: 'zai-org/GLM-5.3-Flash',
        history: _history,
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
        config: _config,
        httpClient: MockClient((_) async => http.Response(payload, 200)),
      );

      final AiReply reply = await service.complete(
        modelId: 'zai-org/GLM-5.3-Flash',
        history: _history,
      );

      expect(reply.content, isEmpty);
      expect(reply.reasoning, isNull);
      expect(reply.finishReason, 'stop');
      expect(reply.promptTokens, isNull);
      expect(reply.completionTokens, isNull);
    });
  });

  group('error mapping', () {
    for (final (int status, AiErrorType expected) in _statusCases) {
      test('complete maps HTTP $status to ${expected.name}', () async {
        final RiverAiService service = RiverAiService(
          config: _config,
          httpClient: MockClient(
            (_) async => _errorResponse(status, 'request rejected'),
          ),
        );

        final AiException error = await _expectAiException(
          () => service.complete(
            modelId: 'zai-org/GLM-5.3-Flash',
            history: _history,
          ),
        );

        expect(error.type, expected);
        expect(error.message, 'request rejected');
      });

      test('listModels maps HTTP $status to ${expected.name}', () async {
        final RiverAiService service = RiverAiService(
          config: _config,
          httpClient: MockClient(
            (_) async => _errorResponse(status, 'request rejected'),
          ),
        );

        final AiException error = await _expectAiException(
          () => service.listModels(),
        );

        expect(error.type, expected);
        expect(error.message, 'request rejected');
      });
    }

    test('maps HTTP 404 to invalidRequest', () async {
      final RiverAiService service = RiverAiService(
        config: _config,
        httpClient: MockClient(
          (_) async => _errorResponse(404, 'no such model'),
        ),
      );

      final AiException error = await _expectAiException(
        () => service.complete(modelId: 'nope', history: _history),
      );

      expect(error.type, AiErrorType.invalidRequest);
      expect(error.message, 'no such model');
    });

    test('maps HTTP 503 to server', () async {
      final RiverAiService service = RiverAiService(
        config: _config,
        httpClient: MockClient(
          (_) async => _errorResponse(503, 'upstream unavailable'),
        ),
      );

      final AiException error = await _expectAiException(
        () => service.listModels(),
      );

      expect(error.type, AiErrorType.server);
      expect(error.message, 'upstream unavailable');
    });

    test('maps an unmapped HTTP status to invalidRequest', () async {
      final RiverAiService service = RiverAiService(
        config: _config,
        httpClient: MockClient(
          (_) async => _errorResponse(418, 'I am a teapot'),
        ),
      );

      final AiException error = await _expectAiException(
        () => service.listModels(),
      );

      expect(error.type, AiErrorType.invalidRequest);
      expect(error.message, 'I am a teapot');
    });

    test('maps HTTP 408 to network', () async {
      final RiverAiService service = RiverAiService(
        config: _config,
        httpClient: MockClient(
          (_) async => _errorResponse(408, 'request timeout'),
        ),
      );

      final AiException error = await _expectAiException(
        () => service.listModels(),
      );

      expect(error.type, AiErrorType.network);
      expect(error.message, 'request timeout');
    });

    test(
      'falls back to a generic message when the body has no detail',
      () async {
        final RiverAiService service = RiverAiService(
          config: _config,
          httpClient: MockClient(
            (_) async => http.Response('gateway blew up', 502),
          ),
        );

        final AiException error = await _expectAiException(
          () => service.listModels(),
        );

        expect(error.type, AiErrorType.server);
        expect(error.message, 'The provider returned HTTP 502.');
      },
    );
  });

  group('missing api key', () {
    test('refuses both calls and never touches the network', () async {
      var calls = 0;
      final RiverAiService service = RiverAiService(
        config: _configWithoutKey,
        httpClient: MockClient((_) async {
          calls++;
          return http.Response('{}', 200);
        }),
      );

      final AiException listError = await _expectAiException(
        () => service.listModels(),
      );
      expect(listError.type, AiErrorType.notConfigured);
      expect(listError.message, isNotEmpty);

      final AiException completeError = await _expectAiException(
        () => service.complete(
          modelId: 'zai-org/GLM-5.3-Flash',
          history: _history,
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

      final AiException error = await _expectAiException(
        () => service.listModels(),
      );

      expect(error.type, AiErrorType.notConfigured);
      expect(calls, 0);
    });
  });

  group('transport failures', () {
    test('maps an http.ClientException to network', () async {
      final RiverAiService service = RiverAiService(
        config: _config,
        httpClient: MockClient((_) async {
          throw http.ClientException('boom');
        }),
      );

      final AiException error = await _expectAiException(
        () => service.listModels(),
      );

      expect(error.type, AiErrorType.network);
      expect(error.message, 'boom');
    });

    test('maps a TimeoutException to network', () async {
      final RiverAiService service = RiverAiService(
        config: _config,
        httpClient: MockClient((_) async {
          throw TimeoutException('too slow');
        }),
      );

      final AiException error = await _expectAiException(
        () => service.complete(
          modelId: 'zai-org/GLM-5.3-Flash',
          history: _history,
        ),
      );

      expect(error.type, AiErrorType.network);
    });

    testWidgets('the built-in request timeout maps to network', (
      WidgetTester tester,
    ) async {
      final Completer<http.Response> never = Completer<http.Response>();
      final RiverAiService service = RiverAiService(
        config: _config,
        httpClient: MockClient((_) => never.future),
      );

      Object? caught;
      final Future<void> call = service
          .complete(modelId: 'zai-org/GLM-5.3-Flash', history: _history)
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

  group('malformed responses', () {
    test('maps a body that is not JSON to unknown', () async {
      final RiverAiService service = RiverAiService(
        config: _config,
        httpClient: MockClient((_) async => http.Response('not-json', 200)),
      );

      final AiException error = await _expectAiException(
        () => service.listModels(),
      );

      expect(error.type, AiErrorType.unknown);
      expect(error.message, contains('malformed'));
    });

    test('maps a malformed completion body to unknown', () async {
      final RiverAiService service = RiverAiService(
        config: _config,
        httpClient: MockClient((_) async => http.Response('not-json', 200)),
      );

      final AiException error = await _expectAiException(
        () => service.complete(
          modelId: 'zai-org/GLM-5.3-Flash',
          history: _history,
        ),
      );

      expect(error.type, AiErrorType.unknown);
    });

    test('maps an empty choices list to unknown', () async {
      final RiverAiService service = RiverAiService(
        config: _config,
        httpClient: MockClient(
          (_) async => http.Response('{"choices":[]}', 200),
        ),
      );

      final AiException error = await _expectAiException(
        () => service.complete(
          modelId: 'zai-org/GLM-5.3-Flash',
          history: _history,
        ),
      );

      expect(error.type, AiErrorType.unknown);
      expect(error.message, contains('no choices'));
    });

    test('maps a body that is not an object to unknown', () async {
      final RiverAiService service = RiverAiService(
        config: _config,
        httpClient: MockClient((_) async => http.Response('[1,2,3]', 200)),
      );

      final AiException error = await _expectAiException(
        () => service.listModels(),
      );

      expect(error.type, AiErrorType.unknown);
      expect(error.message, contains('unexpected payload'));
    });

    test('maps a model list without a data array to unknown', () async {
      final RiverAiService service = RiverAiService(
        config: _config,
        httpClient: MockClient(
          (_) async => http.Response('{"object":"list"}', 200),
        ),
      );

      final AiException error = await _expectAiException(
        () => service.listModels(),
      );

      expect(error.type, AiErrorType.unknown);
      expect(error.message, contains('no model list'));
    });
  });

  group('dispose', () {
    test('does not close a client it does not own', () {
      final _ClosableClient client = _ClosableClient(
        (_) async => http.Response('{}', 200),
      );
      final RiverAiService service = RiverAiService(
        config: _config,
        httpClient: client,
      );

      service.dispose();

      expect(client.isClosed, isFalse);
    });
  });
}

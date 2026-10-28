import 'dart:async';

import 'package:chat_ai_app/core/ai/domain/ai_model.dart';
import 'package:chat_ai_app/core/ai/domain/ai_service.dart';
import 'package:chat_ai_app/core/ai/data/river/river_ai_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'river_test_support.dart';

void main() {
  group('listModels', () {
    test('returns one model per entry of the provider payload', () async {
      final RiverAiService service = RiverAiService(
        config: riverConfig,
        httpClient: MockClient(
          (_) async => http.Response(knownModelsPayload, 200),
        ),
      );
      addTearDown(service.dispose);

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
        config: riverConfig,
        httpClient: MockClient(
          (_) async => http.Response(knownModelsPayload, 200),
        ),
      );
      addTearDown(service.dispose);

      final List<AiModel> models = await service.listModels();

      expect(models.first.displayName, 'DeepSeek V4.1 Flash');
      expect(models.first.label, 'DeepSeek V4.1 Flash');
      expect(models.first.supportsReasoning, isTrue);
      expect(models[2].displayName, 'GLM 5.3 Flash');
      expect(models[3].supportsVision, isTrue);
    });

    test('keeps an unknown model id usable', () async {
      final RiverAiService service = RiverAiService(
        config: riverConfig,
        httpClient: MockClient(
          (_) async => http.Response(modelsWithUnknownPayload, 200),
        ),
      );
      addTearDown(service.dispose);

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
        config: riverConfig,
        httpClient: MockClient((_) async => http.Response(payload, 200)),
      );
      addTearDown(service.dispose);

      final List<AiModel> models = await service.listModels();

      expect(models, hasLength(1));
      expect(models.single.id, 'zai-org/GLM-5.3-Flash');
    });

    test('de-duplicates repeated model ids in first-seen order', () async {
      const String payload = '''
      {
        "data": [
          {"id": "vendor/one"},
          {"id": "vendor/two"},
          {"id": "vendor/one"},
          {"id": "vendor/two"},
          {"id": "vendor/three"}
        ]
      }
      ''';
      final RiverAiService service = RiverAiService(
        config: riverConfig,
        httpClient: MockClient((_) async => http.Response(payload, 200)),
      );
      addTearDown(service.dispose);

      final List<AiModel> models = await service.listModels();

      expect(models.map((AiModel model) => model.id), <String>[
        'vendor/one',
        'vendor/two',
        'vendor/three',
      ], reason: 'a duplicate id would break DropdownButton unique values');
    });

    test('rejects an oversized model list before parsing', () async {
      final RiverAiService service = RiverAiService(
        config: riverConfig,
        httpClient: MockClient(
          (_) async =>
              http.Response('x' * (RiverAiService.maxResponseBytes + 1), 200),
        ),
      );
      addTearDown(service.dispose);

      final AiException error = await expectAiException(
        () => service.listModels(),
      );

      expect(error.type, AiErrorType.server);
      expect(error.message, 'The provider response was too large.');
    });

    test('requests GET /models with the bearer token', () async {
      http.Request? captured;
      final RiverAiService service = RiverAiService(
        config: riverConfig,
        httpClient: MockClient((http.Request request) async {
          captured = request;
          return http.Response(knownModelsPayload, 200);
        }),
      );
      addTearDown(service.dispose);

      await service.listModels();

      expect(captured, isNotNull);
      expect(captured!.method, 'GET');
      expect(captured!.url.toString(), 'https://api.river.ai/v1/models');
      expect(captured!.headers['authorization'], 'Bearer test-key');
      expect(captured!.headers['content-type'], 'application/json');
    });
  });

  group('malformed model lists', () {
    test('maps a body that is not JSON to unknown', () async {
      final RiverAiService service = RiverAiService(
        config: riverConfig,
        httpClient: MockClient((_) async => http.Response('not-json', 200)),
      );
      addTearDown(service.dispose);

      final AiException error = await expectAiException(
        () => service.listModels(),
      );

      expect(error.type, AiErrorType.unknown);
      expect(error.message, contains('malformed'));
    });

    test('maps a body that is not an object to unknown', () async {
      final RiverAiService service = RiverAiService(
        config: riverConfig,
        httpClient: MockClient((_) async => http.Response('[1,2,3]', 200)),
      );
      addTearDown(service.dispose);

      final AiException error = await expectAiException(
        () => service.listModels(),
      );

      expect(error.type, AiErrorType.unknown);
      expect(error.message, contains('unexpected payload'));
    });

    test('maps a model list without a data array to unknown', () async {
      final RiverAiService service = RiverAiService(
        config: riverConfig,
        httpClient: MockClient(
          (_) async => http.Response('{"object":"list"}', 200),
        ),
      );
      addTearDown(service.dispose);

      final AiException error = await expectAiException(
        () => service.listModels(),
      );

      expect(error.type, AiErrorType.unknown);
      expect(error.message, contains('no model list'));
    });
  });

  group('model list size caps', () {
    test('an endless /models body is cancelled at the byte cap', () async {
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
        () => service.listModels(),
      );

      expect(error.type, AiErrorType.server);
      expect(error.message, 'The provider response was too large.');
      expect(
        cancelled,
        isTrue,
        reason: 'the body subscription must be cancelled at the cap',
      );
      expect(
        chunks,
        lessThan(20),
        reason: 'the whole body must never be buffered',
      );
    });

    test('a declared oversized body fails before any read', () async {
      var cancelled = false;
      final StreamController<List<int>> body = StreamController<List<int>>(
        onCancel: () => cancelled = true,
      );
      addTearDown(body.close);
      final RiverAiService service = RiverAiService(
        config: riverConfig,
        httpClient: MockClient.streaming((request, bodyStream) async {
          return http.StreamedResponse(
            body.stream,
            200,
            contentLength: RiverAiService.maxResponseBytes + 1,
          );
        }),
      );
      addTearDown(service.dispose);

      final AiException error = await expectAiException(
        () => service.listModels(),
      );

      expect(error.message, 'The provider response was too large.');
      expect(cancelled, isTrue);
    });
  });
}

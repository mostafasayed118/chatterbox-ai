import 'dart:convert';
import 'dart:typed_data';

import 'package:chat_ai_app/core/ai/data/river/river_engine.dart';
import 'package:chat_ai_app/core/ai/domain/ai_error.dart';
import 'package:chat_ai_app/core/ai/domain/ai_types.dart';
import 'package:chat_ai_app/core/ai/domain/api_config.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

ApiConfig _config() =>
    const ApiConfig(baseUrl: 'https://api.test/v1', apiKey: 'test-key');

void main() {
  test('refuses to list models without a key before any request', () async {
    var calls = 0;
    final engine = RiverEngine(
      config: const ApiConfig(baseUrl: 'https://api.test/v1', apiKey: '   '),
      client: MockClient((http.Request request) async {
        calls++;
        return http.Response('{"data":[]}', 200);
      }),
    );
    addTearDown(engine.dispose);

    await expectLater(
      engine.listModels(),
      throwsA(
        isA<AiErrorException>().having(
          (AiErrorException e) => e.error.kind,
          'kind',
          AiErrorKind.notConfigured,
        ),
      ),
    );
    expect(calls, 0, reason: 'no request may go out without a key');
  });

  test('reports a missing key on the stream before any request', () async {
    var calls = 0;
    final engine = RiverEngine(
      config: const ApiConfig(baseUrl: 'https://api.test/v1', apiKey: ''),
      client: MockClient((http.Request request) async {
        calls++;
        return http.Response('data: [DONE]\n\n', 200);
      }),
    );
    addTearDown(engine.dispose);

    final events =
        await engine
            .stream(const AiRequest(modelId: 'm', messages: <AiMessage>[]))
            .toList();

    expect(events.single, isA<AiFailure>());
    expect((events.single as AiFailure).error.kind, AiErrorKind.notConfigured);
    expect(calls, 0, reason: 'no request may go out without a key');
  });

  test('rejects a non-JSON model list', () async {
    final engine = RiverEngine(
      config: _config(),
      client: MockClient(
        (http.Request request) async => http.Response('not json', 200),
      ),
    );
    addTearDown(engine.dispose);

    await expectLater(
      engine.listModels(),
      throwsA(
        isA<AiErrorException>().having(
          (AiErrorException e) => e.error.kind,
          'kind',
          AiErrorKind.server,
        ),
      ),
    );
  });

  test('rejects a model list without a data array', () async {
    final engine = RiverEngine(
      config: _config(),
      client: MockClient(
        (http.Request request) async => http.Response('{"data":{}}', 200),
      ),
    );
    addTearDown(engine.dispose);

    await expectLater(
      engine.listModels(),
      throwsA(
        isA<AiErrorException>()
            .having(
              (AiErrorException e) => e.error.kind,
              'kind',
              AiErrorKind.server,
            )
            .having(
              (AiErrorException e) => e.error.message,
              'message',
              contains('malformed'),
            ),
      ),
    );
  });

  test('skips non-map entries in the model list', () async {
    final engine = RiverEngine(
      config: _config(),
      client: MockClient(
        (http.Request request) async =>
            http.Response('{"data":[1,"x",{"id":"ok"},{"id":""},{}]}', 200),
      ),
    );
    addTearDown(engine.dispose);

    final models = await engine.listModels();

    expect(models.map((m) => m.id), <String>['ok']);
  });

  test('lists models and removes duplicate ids', () async {
    final engine = RiverEngine(
      config: _config(),
      client: MockClient(
        (http.Request request) async =>
            http.Response('{"data":[{"id":"a"},{"id":"a"},{"id":"b"}]}', 200),
      ),
    );

    final models = await engine.listModels();
    expect(models.map((m) => m.id), <String>['a', 'b']);
    engine.dispose();
  });

  test('parses a non-streaming completion and sends the options', () async {
    http.Request? captured;
    final engine = RiverEngine(
      config: _config(),
      client: MockClient((http.Request request) async {
        captured = request;
        return http.Response(
          jsonEncode(<String, Object?>{
            'choices': <Object?>[
              <String, Object?>{
                'message': <String, Object?>{
                  'content': 'hi',
                  'reasoning_content': 'why',
                },
                'finish_reason': 'stop',
              },
            ],
            'usage': <String, Object?>{
              'prompt_tokens': 3,
              'completion_tokens': 2,
            },
          }),
          200,
        );
      }),
    );

    final reply = await engine.complete(
      const AiRequest(
        modelId: 'model-a',
        messages: <AiMessage>[
          AiMessage(role: AiRole.user, parts: <AiPart>[TextPart('hello')]),
        ],
        options: AiOptions(
          maxTokens: 128,
          temperature: 0.5,
          topP: 0.9,
          seed: 4,
          stop: <String>['END'],
        ),
        stream: false,
      ),
    );

    expect(reply.content, 'hi');
    expect(reply.reasoning, 'why');
    expect(reply.finishReason, 'stop');
    expect(reply.promptTokens, 3);
    expect(reply.completionTokens, 2);
    expect(captured!.headers['authorization'], 'Bearer test-key');
    expect(captured!.headers['content-type'], startsWith('application/json'));

    final body = jsonDecode(captured!.body) as Map<String, Object?>;
    expect(body['model'], 'model-a');
    expect(body['stream'], isFalse);
    expect(body['max_tokens'], 128);
    expect(body['temperature'], 0.5);
    expect(body['top_p'], 0.9);
    expect(body['seed'], 4);
    expect(body['stop'], <String>['END']);
    engine.dispose();
  });

  test('encodes an image part as a data URL', () async {
    String? body;
    final engine = RiverEngine(
      config: _config(),
      client: MockClient((http.Request request) async {
        body = request.body;
        return http.Response(
          '{"choices":[{"message":{"content":"ok"},"finish_reason":"stop"}]}',
          200,
        );
      }),
    );

    await engine.complete(
      AiRequest(
        modelId: 'vision',
        messages: <AiMessage>[
          AiMessage(
            role: AiRole.user,
            parts: <AiPart>[
              const TextPart('look'),
              ImagePart(
                bytes: Uint8List.fromList(<int>[1, 2, 3]),
                mime: 'image/png',
              ),
            ],
          ),
        ],
        stream: false,
      ),
    );

    final content =
        (jsonDecode(body!)['messages'] as List).first['content'] as List;
    expect(content.first['text'], 'look');
    expect(content.last['image_url']['url'], 'data:image/png;base64,AQID');
    engine.dispose();
  });

  test('joins a list-of-parts content instead of stringifying it', () async {
    final engine = RiverEngine(
      config: _config(),
      client: MockClient(
        (http.Request request) async => http.Response(
          jsonEncode(<String, Object?>{
            'choices': <Object?>[
              <String, Object?>{
                'message': <String, Object?>{
                  'content': <Object?>[
                    <String, Object?>{'type': 'text', 'text': 'The PDF says '},
                    <String, Object?>{'type': 'text', 'text': '12345.'},
                  ],
                },
                'finish_reason': 'stop',
              },
            ],
          }),
          200,
        ),
      ),
    );

    final reply = await engine.complete(
      const AiRequest(
        modelId: 'model-a',
        messages: <AiMessage>[],
        stream: false,
      ),
    );

    expect(reply.content, 'The PDF says 12345.');
    engine.dispose();
  });

  test('throws a typed out-of-credits error on 402', () async {
    final engine = RiverEngine(
      config: _config(),
      client: MockClient(
        (http.Request request) async => http.Response('', 402),
      ),
    );

    await expectLater(
      engine.complete(
        const AiRequest(modelId: 'm', messages: <AiMessage>[], stream: false),
      ),
      throwsA(
        isA<AiErrorException>().having(
          (AiErrorException e) => e.error.kind,
          'kind',
          AiErrorKind.outOfCredits,
        ),
      ),
    );
    engine.dispose();
  });

  test('throws a typed context-length error on a 400 code', () async {
    final engine = RiverEngine(
      config: _config(),
      client: MockClient(
        (http.Request request) async =>
            http.Response('{"error":{"code":"context_length_exceeded"}}', 400),
      ),
    );

    await expectLater(
      engine.complete(
        const AiRequest(modelId: 'm', messages: <AiMessage>[], stream: false),
      ),
      throwsA(
        isA<AiErrorException>().having(
          (AiErrorException e) => e.error.kind,
          'kind',
          AiErrorKind.contextLength,
        ),
      ),
    );
    engine.dispose();
  });

  test('a redirect is refused instead of followed', () async {
    var calls = 0;
    final engine = RiverEngine(
      config: _config(),
      client: MockClient((http.Request request) async {
        calls++;
        return http.Response(
          '',
          302,
          headers: <String, String>{'location': 'https://evil.test/'},
        );
      }),
    );

    await expectLater(
      engine.complete(
        const AiRequest(modelId: 'm', messages: <AiMessage>[], stream: false),
      ),
      throwsA(isA<AiErrorException>()),
    );
    expect(calls, 1);
    engine.dispose();
  });

  test('a request timeout becomes a typed timeout error', () async {
    final engine = RiverEngine(
      config: _config(),
      requestTimeout: const Duration(milliseconds: 20),
      client: MockClient((http.Request request) async {
        await Future<void>.delayed(const Duration(seconds: 1));
        return http.Response('{}', 200);
      }),
    );

    await expectLater(
      engine.complete(
        const AiRequest(modelId: 'm', messages: <AiMessage>[], stream: false),
      ),
      throwsA(
        isA<AiErrorException>().having(
          (AiErrorException e) => e.error.kind,
          'kind',
          AiErrorKind.timeout,
        ),
      ),
    );
    engine.dispose();
  });
}

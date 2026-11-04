import 'dart:convert';

import 'package:chat_ai_app/core/ai/data/river/river_ai_service.dart';
import 'package:chat_ai_app/core/ai/data/river/river_engine.dart';
import 'package:chat_ai_app/core/ai/domain/ai_error.dart';
import 'package:chat_ai_app/core/ai/domain/ai_service.dart';
import 'package:chat_ai_app/core/ai/domain/ai_types.dart';
import 'package:chat_ai_app/core/ai/domain/api_config.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const ApiConfig _config = ApiConfig(
  baseUrl: 'https://api.test/v1',
  apiKey: 'test-key',
);

String _sse(List<String> frames, {bool done = true}) {
  final buffer = StringBuffer();
  for (final frame in frames) {
    buffer.write('data: $frame\n\n');
  }
  if (done) buffer.write('data: [DONE]\n\n');
  return buffer.toString();
}

Future<String> _oldError(int status, String body) async {
  final service = RiverAiService(
    config: _config,
    httpClient: MockClient(
      (http.Request request) async => http.Response(body, status),
    ),
  );
  try {
    await service.complete(
      modelId: 'm',
      history: const <AiTurn>[AiTurn(role: 'user', content: 'hi')],
    );
    return 'none';
  } on AiException catch (error) {
    return error.type.name;
  } finally {
    service.dispose();
  }
}

Future<String> _newError(int status, String body) async {
  final engine = RiverEngine(
    config: _config,
    client: MockClient(
      (http.Request request) async => http.Response(body, status),
    ),
  );
  try {
    await engine.complete(
      const AiRequest(
        modelId: 'm',
        messages: <AiMessage>[
          AiMessage(role: AiRole.user, parts: <AiPart>[TextPart('hi')]),
        ],
        stream: false,
      ),
    );
    return 'none';
  } on AiErrorException catch (error) {
    return error.error.kind.name;
  } finally {
    engine.dispose();
  }
}

void main() {
  test('the error parity matrix keeps the intended changes explicit', () async {
    final cases = <({int status, String body, String oldKind, String newKind})>[
      (status: 401, body: '', oldKind: 'unauthorized', newKind: 'unauthorized'),
      (
        status: 402,
        body: '',
        oldKind: 'invalidRequest',
        newKind: 'outOfCredits',
      ),
      (status: 403, body: '', oldKind: 'unauthorized', newKind: 'unauthorized'),
      (
        status: 404,
        body: '',
        oldKind: 'invalidRequest',
        newKind: 'invalidRequest',
      ),
      (status: 429, body: '', oldKind: 'rateLimited', newKind: 'rateLimited'),
      (status: 500, body: '', oldKind: 'server', newKind: 'server'),
      (
        status: 400,
        body: '{"error":{"code":"context_length_exceeded"}}',
        oldKind: 'invalidRequest',
        newKind: 'contextLength',
      ),
    ];

    for (final testCase in cases) {
      expect(
        await _oldError(testCase.status, testCase.body),
        testCase.oldKind,
        reason: 'old ${testCase.status}',
      );
      expect(
        await _newError(testCase.status, testCase.body),
        testCase.newKind,
        reason: 'new ${testCase.status}',
      );
    }
  });

  test('a 200 completion has the same content on both paths', () async {
    final body = jsonEncode(<String, Object?>{
      'choices': <Object?>[
        <String, Object?>{
          'message': <String, Object?>{
            'content': 'same answer',
            'reasoning_content': 'same reasoning',
          },
          'finish_reason': 'stop',
        },
      ],
    });
    final oldService = RiverAiService(
      config: _config,
      httpClient: MockClient(
        (http.Request request) async => http.Response(body, 200),
      ),
    );
    final engine = RiverEngine(
      config: _config,
      client: MockClient(
        (http.Request request) async => http.Response(body, 200),
      ),
    );

    final oldReply = await oldService.complete(
      modelId: 'm',
      history: const <AiTurn>[AiTurn(role: 'user', content: 'hi')],
    );
    final newReply = await engine.complete(
      const AiRequest(
        modelId: 'm',
        messages: <AiMessage>[
          AiMessage(role: AiRole.user, parts: <AiPart>[TextPart('hi')]),
        ],
        stream: false,
      ),
    );

    expect(newReply.content, oldReply.content);
    expect(newReply.reasoning, oldReply.reasoning);
    expect(newReply.finishReason, oldReply.finishReason);
    oldService.dispose();
    engine.dispose();
  });

  test('a truncated stream is truncated on both paths', () async {
    final sse = _sse(<String>[
      '{"choices":[{"delta":{"content":"partial"}}]}',
    ], done: false);

    final oldService = RiverAiService(
      config: _config,
      httpClient: MockClient.streaming(
        (http.BaseRequest request, http.ByteStream body) async =>
            http.StreamedResponse(
              Stream<List<int>>.value(utf8.encode(sse)),
              200,
            ),
      ),
    );
    final oldEvents =
        await oldService
            .stream(
              modelId: 'm',
              history: const <AiTurn>[AiTurn(role: 'user', content: 'hi')],
            )
            .toList();
    oldService.dispose();

    final engine = RiverEngine(
      config: _config,
      client: MockClient.streaming(
        (http.BaseRequest request, http.ByteStream body) async =>
            http.StreamedResponse(
              Stream<List<int>>.value(utf8.encode(sse)),
              200,
            ),
      ),
    );
    final newEvents =
        await engine
            .stream(
              const AiRequest(
                modelId: 'm',
                messages: <AiMessage>[
                  AiMessage(role: AiRole.user, parts: <AiPart>[TextPart('hi')]),
                ],
              ),
            )
            .toList();
    engine.dispose();

    expect(oldEvents.last.truncated, isTrue);
    expect(newEvents.whereType<AiFinished>().single.truncated, isTrue);
    expect(
      oldEvents.map((AiStreamEvent e) => e.contentDelta).join(),
      newEvents.whereType<AiDelta>().map((AiDelta e) => e.content).join(),
    );
  });

  test('content_filter is labelled on the new path', () async {
    final sse = _sse(<String>[
      '{"choices":[{"delta":{},"finish_reason":"content_filter"}]}',
    ]);
    final engine = RiverEngine(
      config: _config,
      client: MockClient.streaming(
        (http.BaseRequest request, http.ByteStream body) async =>
            http.StreamedResponse(
              Stream<List<int>>.value(utf8.encode(sse)),
              200,
            ),
      ),
    );
    final events =
        await engine
            .stream(
              const AiRequest(
                modelId: 'm',
                messages: <AiMessage>[
                  AiMessage(role: AiRole.user, parts: <AiPart>[TextPart('hi')]),
                ],
              ),
            )
            .toList();
    engine.dispose();

    expect(
      events.whereType<AiNotice>().map((AiNotice e) => e.kind),
      contains(AiNoticeKind.contentFilter),
    );
  });

  test(
    'the request keeps the model, messages, budget and auth header',
    () async {
      String? oldBody;
      String? newBody;
      String? oldAuth;
      String? newAuth;

      const response =
          '{"choices":[{"message":{"content":"ok"},"finish_reason":"stop"}]}';
      final oldService = RiverAiService(
        config: _config,
        httpClient: MockClient((http.Request request) async {
          oldBody = request.body;
          oldAuth = request.headers['authorization'];
          return http.Response(response, 200);
        }),
      );
      await oldService.complete(
        modelId: 'm',
        history: const <AiTurn>[AiTurn(role: 'user', content: 'hi')],
        maxTokens: 1024,
      );
      oldService.dispose();

      final engine = RiverEngine(
        config: _config,
        client: MockClient((http.Request request) async {
          newBody = request.body;
          newAuth = request.headers['authorization'];
          return http.Response(response, 200);
        }),
      );
      await engine.complete(
        const AiRequest(
          modelId: 'm',
          messages: <AiMessage>[
            AiMessage(role: AiRole.user, parts: <AiPart>[TextPart('hi')]),
          ],
          options: AiOptions(maxTokens: 1024),
          stream: false,
        ),
      );
      engine.dispose();

      final oldJson = jsonDecode(oldBody!) as Map<String, Object?>;
      final newJson = jsonDecode(newBody!) as Map<String, Object?>;
      expect(newJson['model'], oldJson['model']);
      expect(newJson['max_tokens'], oldJson['max_tokens']);
      expect(newJson['stream'], isFalse);
      expect(newAuth, oldAuth);

      final oldMessage = (oldJson['messages'] as List).single as Map;
      final newMessage = (newJson['messages'] as List).single as Map;
      expect(newMessage['role'], oldMessage['role']);
      final newContent = (newMessage['content'] as List).single as Map;
      expect(newContent['text'], oldMessage['content']);
    },
  );
}

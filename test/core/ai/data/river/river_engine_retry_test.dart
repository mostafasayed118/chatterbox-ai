import 'dart:math';

import 'package:chat_ai_app/core/ai/data/river/retry_policy.dart';
import 'package:chat_ai_app/core/ai/data/river/river_engine.dart';
import 'package:chat_ai_app/core/ai/domain/ai_error.dart';
import 'package:chat_ai_app/core/ai/domain/ai_types.dart';
import 'package:chat_ai_app/core/ai/domain/api_config.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const ApiConfig _config = ApiConfig(
  baseUrl: 'https://api.test/v1',
  apiKey: 'test-key',
);

RetryPolicy _fastPolicy({int maxAttempts = 3}) => RetryPolicy(
  maxAttempts: maxAttempts,
  baseDelay: const Duration(milliseconds: 1),
  maxDelay: const Duration(milliseconds: 10),
  jitter: 0,
  random: Random(1),
);

void main() {
  test('retries a 500 until the completion succeeds', () async {
    var calls = 0;
    final engine = RiverEngine(
      config: _config,
      retryPolicy: _fastPolicy(),
      client: MockClient((http.Request request) async {
        calls++;
        if (calls < 3) return http.Response('', 500);
        return http.Response(
          '{"choices":[{"message":{"content":"ok"},"finish_reason":"stop"}]}',
          200,
        );
      }),
    );

    final reply = await engine.complete(
      const AiRequest(modelId: 'm', messages: <AiMessage>[], stream: false),
    );

    expect(calls, 3);
    expect(reply.content, 'ok');
    engine.dispose();
  });

  test('a zero Retry-After still waits for the bounded backoff', () async {
    var calls = 0;
    final engine = RiverEngine(
      config: _config,
      retryPolicy: _fastPolicy(),
      client: MockClient((http.Request request) async {
        calls++;
        if (calls == 1) {
          return http.Response(
            '',
            429,
            headers: <String, String>{'retry-after': '0'},
          );
        }
        return http.Response(
          '{"choices":[{"message":{"content":"ok"},"finish_reason":"stop"}]}',
          200,
        );
      }),
    );

    final reply = await engine.complete(
      const AiRequest(modelId: 'm', messages: <AiMessage>[], stream: false),
    );

    expect(calls, 2);
    expect(reply.content, 'ok');
    engine.dispose();
  });

  test('a 400 is never retried', () async {
    var calls = 0;
    final engine = RiverEngine(
      config: _config,
      retryPolicy: _fastPolicy(),
      client: MockClient((http.Request request) async {
        calls++;
        return http.Response('', 400);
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

  test('zero attempts makes exactly one call', () async {
    var calls = 0;
    final engine = RiverEngine(
      config: _config,
      retryPolicy: _fastPolicy(maxAttempts: 0),
      client: MockClient((http.Request request) async {
        calls++;
        return http.Response('', 500);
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

  test('a streaming retry emits a retrying notice', () async {
    var calls = 0;
    final engine = RiverEngine(
      config: _config,
      retryPolicy: _fastPolicy(),
      client: MockClient((http.Request request) async {
        calls++;
        if (calls == 1) return http.Response('', 500);
        return http.Response('data: [DONE]\n\n', 200);
      }),
    );

    final events =
        await engine
            .stream(const AiRequest(modelId: 'm', messages: <AiMessage>[]))
            .toList();

    expect(calls, 2);
    expect(
      events.whereType<AiNotice>().map((AiNotice e) => e.kind),
      contains(AiNoticeKind.retrying),
    );
    engine.dispose();
  });

  test('cancelling during the backoff stops further calls', () async {
    var calls = 0;
    final engine = RiverEngine(
      config: _config,
      retryPolicy: RetryPolicy(
        maxAttempts: 5,
        baseDelay: const Duration(milliseconds: 200),
        maxDelay: const Duration(milliseconds: 200),
        jitter: 0,
        random: Random(1),
      ),
      client: MockClient((http.Request request) async {
        calls++;
        return http.Response('', 500);
      }),
    );

    final subscription = engine
        .stream(const AiRequest(modelId: 'm', messages: <AiMessage>[]))
        .listen((_) {});
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await subscription.cancel();
    await Future<void>.delayed(const Duration(milliseconds: 300));

    expect(calls, 1);
    engine.dispose();
  });
}

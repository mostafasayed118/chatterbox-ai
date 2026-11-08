import 'dart:async';
import 'dart:convert';

import 'package:chat_ai_app/core/ai/data/river/http_error_mapper.dart';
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

RiverEngine _engine(MockClient client, {Duration? timeout}) =>
    RiverEngine(config: _config, client: client, requestTimeout: timeout);

MockClient _streaming(List<String> chunks) {
  return MockClient.streaming(
    (http.BaseRequest request, http.ByteStream body) async =>
        http.StreamedResponse(
          Stream<List<int>>.fromIterable(chunks.map(utf8.encode)),
          200,
          headers: <String, String>{'content-type': 'text/event-stream'},
        ),
  );
}

Future<List<AiEvent>> _collect(Stream<AiEvent> stream) => stream.toList();

void main() {
  test('requests usage with the streaming body', () async {
    http.Request? captured;
    final engine = _engine(
      MockClient.streaming((
        http.BaseRequest request,
        http.ByteStream body,
      ) async {
        captured = request as http.Request;
        return http.StreamedResponse(
          Stream<List<int>>.value(utf8.encode('data: [DONE]\n\n')),
          200,
        );
      }),
    );

    await engine
        .stream(const AiRequest(modelId: 'm', messages: <AiMessage>[]))
        .toList();

    final body = jsonDecode(captured!.body) as Map<String, Object?>;
    expect(body['stream_options'], <String, Object?>{'include_usage': true});
    expect(captured!.headers['user-agent'], 'ChatterBox/1.0.0');
    engine.dispose();
  });

  test('emits deltas and a finish event', () async {
    final engine = _engine(
      _streaming(<String>[
        'data: {"choices":[{"delta":{"content":"Hel"}}]}\n\n',
        'data: {"choices":[{"delta":{"content":"lo"}}]}\n\n',
        'data: [DONE]\n\n',
      ]),
    );

    final events = await _collect(
      engine.stream(const AiRequest(modelId: 'm', messages: <AiMessage>[])),
    );

    expect(events.whereType<AiDelta>().map((AiDelta e) => e.content), <String>[
      'Hel',
      'lo',
    ]);
    expect(events.last, isA<AiFinished>());
    engine.dispose();
  });

  test('joins a list-of-parts delta instead of stringifying it', () async {
    final engine = _engine(
      _streaming(<String>[
        'data: {"choices":[{"delta":{"content":[{"type":"text","text":"Hel"},{"type":"text","text":"lo"}]}}]}\n\n',
        'data: [DONE]\n\n',
      ]),
    );

    final events = await _collect(
      engine.stream(const AiRequest(modelId: 'm', messages: <AiMessage>[])),
    );

    expect(events.whereType<AiDelta>().single.content, 'Hello');
    engine.dispose();
  });

  test('keeps a delta that arrives with the finish reason', () async {
    final engine = _engine(
      _streaming(<String>[
        'data: {"choices":[{"delta":{"content":"end"},"finish_reason":"stop"}]}\n\n',
        'data: [DONE]\n\n',
      ]),
    );

    final events = await _collect(
      engine.stream(const AiRequest(modelId: 'm', messages: <AiMessage>[])),
    );

    expect(events.whereType<AiDelta>().single.content, 'end');
    expect(events.whereType<AiFinished>().single.finishReason, 'stop');
    engine.dispose();
  });

  test(
    'an error frame becomes a typed failure after the earlier deltas',
    () async {
      final engine = _engine(
        _streaming(<String>[
          'data: {"choices":[{"delta":{"content":"part"}}]}\n\n',
          'data: {"error":{"code":"content_filter","message":"upstream died"}}\n\n',
        ]),
      );

      final events = await _collect(
        engine.stream(const AiRequest(modelId: 'm', messages: <AiMessage>[])),
      );

      expect(events.whereType<AiDelta>().single.content, 'part');
      final failure = events.whereType<AiFailure>().single;
      expect(failure.error.kind, AiErrorKind.contentFilter);
      expect(failure.error.message, 'upstream died');
      engine.dispose();
    },
  );

  test('emits reasoning deltas', () async {
    final engine = _engine(
      _streaming(<String>[
        'data: {"choices":[{"delta":{"reasoning_content":"think"}}]}\n\n',
        'data: [DONE]\n\n',
      ]),
    );

    final events = await _collect(
      engine.stream(const AiRequest(modelId: 'm', messages: <AiMessage>[])),
    );

    expect(events.whereType<AiDelta>().single.reasoning, 'think');
    engine.dispose();
  });

  test('emits usage from the final frame', () async {
    final engine = _engine(
      _streaming(<String>[
        'data: {"choices":[],"usage":{"prompt_tokens":4,"completion_tokens":2}}\n\n',
        'data: [DONE]\n\n',
      ]),
    );

    final events = await _collect(
      engine.stream(const AiRequest(modelId: 'm', messages: <AiMessage>[])),
    );

    final usage = events.whereType<AiUsage>().single;
    expect(usage.promptTokens, 4);
    expect(usage.completionTokens, 2);
    engine.dispose();
  });

  test('labels a content-filtered finish', () async {
    final engine = _engine(
      _streaming(<String>[
        'data: {"choices":[{"delta":{},"finish_reason":"content_filter"}]}\n\n',
        'data: [DONE]\n\n',
      ]),
    );

    final events = await _collect(
      engine.stream(const AiRequest(modelId: 'm', messages: <AiMessage>[])),
    );

    expect(
      events.whereType<AiNotice>().map((AiNotice e) => e.kind),
      contains(AiNoticeKind.contentFilter),
    );
    engine.dispose();
  });

  test('marks a clean close without a terminal frame as truncated', () async {
    final engine = _engine(
      _streaming(<String>[
        'data: {"choices":[{"delta":{"content":"partial"}}]}\n\n',
      ]),
    );

    final events = await _collect(
      engine.stream(const AiRequest(modelId: 'm', messages: <AiMessage>[])),
    );

    expect(events.whereType<AiFinished>().single.truncated, isTrue);
    engine.dispose();
  });

  test('a malformed frame is a notice, not a lost delta', () async {
    final engine = _engine(
      _streaming(<String>[
        'data: not-json\n\n',
        'data: {"choices":[{"delta":{"content":"still here"}}]}\n\n',
        'data: [DONE]\n\n',
      ]),
    );

    final events = await _collect(
      engine.stream(const AiRequest(modelId: 'm', messages: <AiMessage>[])),
    );

    expect(
      events.whereType<AiNotice>().map((AiNotice e) => e.kind),
      contains(AiNoticeKind.parseError),
    );
    expect(events.whereType<AiDelta>().single.content, 'still here');
    engine.dispose();
  });

  test('cancelling the subscription stops the response stream', () async {
    final controller = StreamController<List<int>>();
    var cancelled = false;
    controller.onCancel = () {
      cancelled = true;
    };
    final engine = _engine(
      MockClient.streaming(
        (http.BaseRequest request, http.ByteStream body) async =>
            http.StreamedResponse(controller.stream, 200),
      ),
    );

    final subscription = engine
        .stream(const AiRequest(modelId: 'm', messages: <AiMessage>[]))
        .listen((_) {});
    controller.add(
      utf8.encode('data: {"choices":[{"delta":{"content":"a"}}]}\n\n'),
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await subscription.cancel();
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(cancelled, isTrue);
    unawaited(controller.close());
    engine.dispose();
  });

  test('a truncated error body is not parsed as the message', () async {
    final engine = _engine(
      MockClient.streaming(
        (http.BaseRequest request, http.ByteStream body) async =>
            http.StreamedResponse(
              Stream<List<int>>.value(
                List<int>.filled(HttpErrorMapper.maxErrorBodyBytes + 1, 0x78),
              ),
              400,
            ),
      ),
    );

    final events = await _collect(
      engine.stream(const AiRequest(modelId: 'm', messages: <AiMessage>[])),
    );

    final failure = events.whereType<AiFailure>().single;
    expect(failure.error.message, 'The provider returned HTTP 400.');
    expect(failure.error.message, isNot(contains('xxx')));
    engine.dispose();
  });

  test('a stalled body fails with a timeout', () async {
    final controller = StreamController<List<int>>();
    final engine = _engine(
      MockClient.streaming(
        (http.BaseRequest request, http.ByteStream body) async =>
            http.StreamedResponse(controller.stream, 200),
      ),
      timeout: const Duration(milliseconds: 120),
    );

    final events = await _collect(
      engine.stream(const AiRequest(modelId: 'm', messages: <AiMessage>[])),
    ).timeout(const Duration(seconds: 5));

    expect(
      events.whereType<AiFailure>().single.error.kind,
      AiErrorKind.timeout,
    );
    expect(controller.hasListener, isFalse);
    await controller.close();
    engine.dispose();
  });

  test('a body over the byte cap fails as a server error', () async {
    final engine = _engine(
      _streaming(<String>['x' * (RiverEngine.maxResponseBytes + 1)]),
    );

    final events = await _collect(
      engine.stream(const AiRequest(modelId: 'm', messages: <AiMessage>[])),
    );

    final failure = events.whereType<AiFailure>().single;
    expect(failure.error.kind, AiErrorKind.server);
    expect(failure.error.message, contains('too large'));
    engine.dispose();
  });

  test('decoded text over the char cap fails as a server error', () async {
    final engine = _engine(
      _streaming(<String>['a' * (RiverEngine.maxResponseChars + 1)]),
    );

    final events = await _collect(
      engine.stream(const AiRequest(modelId: 'm', messages: <AiMessage>[])),
    );

    final failure = events.whereType<AiFailure>().single;
    expect(failure.error.kind, AiErrorKind.server);
    expect(failure.error.message, contains('too large'));
    engine.dispose();
  });

  test('a mid-stream failure keeps the deltas already emitted', () async {
    final controller = StreamController<List<int>>();
    final engine = _engine(
      MockClient.streaming(
        (http.BaseRequest request, http.ByteStream body) async =>
            http.StreamedResponse(controller.stream, 200),
      ),
    );

    final events = <AiEvent>[];
    final done = Completer<void>();
    engine
        .stream(const AiRequest(modelId: 'm', messages: <AiMessage>[]))
        .listen(events.add, onDone: done.complete);

    controller.add(
      utf8.encode('data: {"choices":[{"delta":{"content":"a"}}]}\n\n'),
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    controller.addError(http.ClientException('boom'));
    await controller.close();
    await done.future;

    expect(events.whereType<AiDelta>().single.content, 'a');
    expect(
      events.whereType<AiFailure>().single.error.kind,
      AiErrorKind.network,
    );
    engine.dispose();
  });
}

import 'dart:async';

import 'package:chat_ai_app/core/ai/domain/ai_error.dart';
import 'package:chat_ai_app/core/ai/domain/ai_service.dart' show AiReply;
import 'package:chat_ai_app/core/ai/domain/ai_types.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_ai_gateway.dart';

AiRequest _request() => const AiRequest(
  modelId: 'deepseek-ai/DeepSeek-V4.1-Flash',
  messages: <AiMessage>[
    AiMessage(role: AiRole.user, parts: <AiPart>[TextPart('hi')]),
  ],
);

void main() {
  test('lists the configured models', () async {
    final gateway = FakeAiGateway();
    final models = await gateway.listModels();
    expect(models, isNotEmpty);
    expect(gateway.listModelsCalls, 1);
  });

  test('streams the reply as a delta and a finish', () async {
    final gateway = FakeAiGateway();
    final events = await gateway.stream(_request()).toList();

    expect(events, hasLength(2));
    expect(events.first, isA<AiDelta>());
    expect((events.first as AiDelta).content, 'Hello from the fake model');
    expect(events.last, isA<AiFinished>());
    expect(gateway.streamCalls, 1);
    expect(gateway.lastRequest, _request());
  });

  test('a typed error becomes an AiFailure event', () async {
    final gateway = FakeAiGateway(
      error: const AiErrorException(AiError(AiErrorKind.rateLimited)),
    );
    final events = await gateway.stream(_request()).toList();

    expect(events.single, isA<AiFailure>());
    expect((events.single as AiFailure).error.kind, AiErrorKind.rateLimited);
  });

  test('a reply gate holds a completion', () async {
    final gate = Completer<AiReply>();
    final gateway = FakeAiGateway(replyGate: gate);
    final future = gateway.complete(_request());

    expect(gateway.completeCalls, 1);
    gate.complete(const AiReply(content: 'gated'));
    expect((await future).content, 'gated');
  });
}

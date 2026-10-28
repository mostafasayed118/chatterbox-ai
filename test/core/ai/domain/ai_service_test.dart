import 'package:chat_ai_app/core/ai/domain/ai_model.dart';
import 'package:chat_ai_app/core/ai/domain/ai_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/fake_ai_service.dart';

/// Minimal implementation that relies on the inherited [AiService.dispose].
class _MinimalService extends AiService {
  @override
  Future<List<AiModel>> listModels() async => const <AiModel>[];

  @override
  Future<AiReply> complete({
    required String modelId,
    required List<AiTurn> history,
    int maxTokens = 1024,
  }) async => const AiReply(content: '');
}

/// Overrides [AiService.complete] only, so [AiService.stream] runs for real.
class _CompleteOnlyService extends AiService {
  _CompleteOnlyService(this.reply);

  final AiReply reply;

  @override
  Future<List<AiModel>> listModels() async => const <AiModel>[];

  @override
  Future<AiReply> complete({
    required String modelId,
    required List<AiTurn> history,
    int maxTokens = 1024,
  }) async => reply;
}

/// Fails every completion, still leaving [AiService.stream] as the default.
class _FailingCompleteService extends AiService {
  _FailingCompleteService(this.failure);

  final AiException failure;

  @override
  Future<List<AiModel>> listModels() async => const <AiModel>[];

  @override
  Future<AiReply> complete({
    required String modelId,
    required List<AiTurn> history,
    int maxTokens = 1024,
  }) async => throw failure;
}

void main() {
  group('AiTurn', () {
    test('keeps the role and the content', () {
      const AiTurn turn = AiTurn(role: 'user', content: 'Hi');

      expect(turn.role, 'user');
      expect(turn.content, 'Hi');
    });

    test('two turns with the same role and content are equal', () {
      expect(
        const AiTurn(role: 'user', content: 'Hi'),
        const AiTurn(role: 'user', content: 'Hi'),
      );
    });

    test('equal turns share the same hash code', () {
      expect(
        const AiTurn(role: 'user', content: 'Hi').hashCode,
        const AiTurn(role: 'user', content: 'Hi').hashCode,
      );
    });

    test('turns with a different role are not equal', () {
      expect(
        const AiTurn(role: 'user', content: 'Hi'),
        isNot(const AiTurn(role: 'assistant', content: 'Hi')),
      );
    });

    test('turns with a different content are not equal', () {
      expect(
        const AiTurn(role: 'user', content: 'Hi'),
        isNot(const AiTurn(role: 'user', content: 'Bye')),
      );
    });
  });

  group('AiReply', () {
    test('defaults the optional fields to null', () {
      const AiReply reply = AiReply(content: 'Hello');

      expect(reply.content, 'Hello');
      expect(reply.reasoning, isNull);
      expect(reply.finishReason, isNull);
      expect(reply.promptTokens, isNull);
      expect(reply.completionTokens, isNull);
    });

    test('keeps every parsed value', () {
      const AiReply reply = AiReply(
        content: 'Hello',
        reasoning: 'thinking',
        finishReason: 'stop',
        promptTokens: 19,
        completionTokens: 28,
      );

      expect(reply.content, 'Hello');
      expect(reply.reasoning, 'thinking');
      expect(reply.finishReason, 'stop');
      expect(reply.promptTokens, 19);
      expect(reply.completionTokens, 28);
    });

    test('does not leak the answer through toString', () {
      const AiReply reply = AiReply(content: 'super secret answer');

      expect(reply.toString(), isNot(contains('super secret answer')));
    });
  });

  group('AiException', () {
    test('keeps the type and the message', () {
      const AiException error = AiException(
        AiErrorType.rateLimited,
        'slow down',
      );

      expect(error.type, AiErrorType.rateLimited);
      expect(error.message, 'slow down');
    });

    test('toString names the error type', () {
      const AiException error = AiException(
        AiErrorType.unauthorized,
        'bad key',
      );

      expect(error.toString(), contains('unauthorized'));
      expect(error.toString(), contains('bad key'));
    });

    test('every failure category is available', () {
      expect(AiErrorType.values, hasLength(7));
      expect(
        AiErrorType.values.map((AiErrorType type) => type.name),
        containsAll(<String>[
          'notConfigured',
          'network',
          'unauthorized',
          'rateLimited',
          'invalidRequest',
          'server',
          'unknown',
        ]),
      );
    });
  });

  group('AiService', () {
    test('dispose has a default no-op implementation', () {
      final _MinimalService service = _MinimalService();

      expect(service.dispose, returnsNormally);
    });

    test('the fake service records the completion arguments', () async {
      final FakeAiService fake = FakeAiService(
        reply: const AiReply(content: 'hi'),
      );

      final AiReply reply = await fake.complete(
        modelId: 'zai-org/GLM-5.3-Flash',
        history: const <AiTurn>[AiTurn(role: 'user', content: 'Hi')],
        maxTokens: 64,
      );

      expect(reply.content, 'hi');
      expect(fake.completeCalls, 1);
      expect(fake.lastModelId, 'zai-org/GLM-5.3-Flash');
      expect(fake.lastMaxTokens, 64);
      expect(fake.lastHistory, hasLength(1));
      expect(fake.lastHistory!.single.content, 'Hi');
    });

    test('the fake service serves the models it was built with', () async {
      final FakeAiService fake = FakeAiService(
        models: const <AiModel>[AiModel(id: 'fake/model')],
      );

      final List<AiModel> models = await fake.listModels();

      expect(models, hasLength(1));
      expect(fake.listModelsCalls, 1);
    });
  });

  group('AiService.stream (production default)', () {
    test('wraps complete() in exactly one terminal event', () async {
      final _CompleteOnlyService service = _CompleteOnlyService(
        const AiReply(
          content: 'the answer',
          reasoning: 'the thinking',
          finishReason: 'stop',
        ),
      );

      final List<AiStreamEvent> events =
          await service
              .stream(
                modelId: 'zai-org/GLM-5.3-Flash',
                history: const <AiTurn>[AiTurn(role: 'user', content: 'Hi')],
                maxTokens: 64,
              )
              .toList();

      expect(events, hasLength(1));
      final AiStreamEvent event = events.single;
      expect(event.contentDelta, 'the answer');
      expect(event.reasoningDelta, 'the thinking');
      expect(event.finishReason, 'stop');
      expect(event.done, isTrue);
    });

    test('reports a missing reasoning trace as an empty delta', () async {
      final _CompleteOnlyService service = _CompleteOnlyService(
        const AiReply(content: 'plain'),
      );

      final List<AiStreamEvent> events =
          await service
              .stream(
                modelId: 'zai-org/GLM-5.3-Flash',
                history: const <AiTurn>[AiTurn(role: 'user', content: 'Hi')],
              )
              .toList();

      expect(events.single.reasoningDelta, isEmpty);
      expect(events.single.finishReason, isNull);
    });

    test('propagates a complete() failure instead of swallowing it', () async {
      const AiException failure = AiException(
        AiErrorType.rateLimited,
        'slow down',
      );
      final _FailingCompleteService service = _FailingCompleteService(failure);

      await expectLater(
        service
            .stream(
              modelId: 'zai-org/GLM-5.3-Flash',
              history: const <AiTurn>[AiTurn(role: 'user', content: 'Hi')],
            )
            .toList(),
        throwsA(failure),
      );
    });
  });
}

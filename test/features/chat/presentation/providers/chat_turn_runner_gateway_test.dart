import 'package:chat_ai_app/core/ai/domain/ai_error.dart';
import 'package:chat_ai_app/core/ai/domain/ai_types.dart';
import 'package:chat_ai_app/features/chat/domain/entities/chat_notice.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/chat_turn_runner.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/streaming_answer.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Future<ChatTurnOutcome?> _run(
  List<AiEvent> events, {
  bool abandoned = false,
}) async {
  final container = ProviderContainer();
  addTearDown(container.dispose);
  final runner = ChatTurnRunner();
  return runner.runGateway(
    () => Stream<AiEvent>.fromIterable(events),
    conversationId: 'c1',
    requestId: 1,
    abandoned: () => abandoned,
    streaming: container.read(streamingAnswerProvider.notifier),
    clearStreaming: () {},
  );
}

void main() {
  test('accumulates deltas and a finish', () async {
    final outcome = await _run(const <AiEvent>[
      AiDelta(content: 'Hel'),
      AiDelta(content: 'lo'),
      AiFinished(finishReason: 'stop'),
    ]);

    expect(outcome, isA<ChatTurnAnswer>());
    final answer = outcome! as ChatTurnAnswer;
    expect(answer.text, 'Hello');
    expect(answer.truncated, isFalse);
    expect(answer.notice, isNull);
  });

  test('labels a content-filtered answer', () async {
    final outcome = await _run(const <AiEvent>[
      AiDelta(content: 'partial'),
      AiNotice(AiNoticeKind.contentFilter),
      AiFinished(finishReason: 'content_filter'),
    ]);

    final answer = outcome! as ChatTurnAnswer;
    expect(answer.text, 'partial');
    expect(answer.notice!.kind, ChatNoticeKind.contentFilter);
  });

  test('maps a failure to its chat code', () async {
    final outcome = await _run(const <AiEvent>[
      AiFailure(AiError(AiErrorKind.outOfCredits)),
    ]);

    final failure = outcome! as ChatTurnFailure;
    expect(failure.code, ChatErrorCode.outOfCredits);
  });

  test('reasoning-only length is a reasoning budget failure', () async {
    final outcome = await _run(const <AiEvent>[
      AiDelta(reasoning: 'thinking'),
      AiFinished(finishReason: 'length'),
    ]);

    final failure = outcome! as ChatTurnFailure;
    expect(failure.code, ChatErrorCode.reasoningBudget);
  });

  test('a stream that ends without a terminal frame is truncated', () async {
    final outcome = await _run(const <AiEvent>[AiDelta(content: 'partial')]);

    final answer = outcome! as ChatTurnAnswer;
    expect(answer.truncated, isTrue);
  });

  test('an abandoned request returns null', () async {
    final outcome = await _run(const <AiEvent>[
      AiDelta(content: 'partial'),
      AiFinished(),
    ], abandoned: true);
    expect(outcome, isNull);
  });
}

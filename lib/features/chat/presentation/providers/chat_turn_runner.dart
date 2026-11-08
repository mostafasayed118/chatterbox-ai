import 'dart:async';

import 'package:chat_ai_app/core/ai/domain/ai_error.dart';
import 'package:chat_ai_app/core/ai/domain/ai_types.dart';
import 'package:chat_ai_app/features/chat/domain/entities/chat_notice.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/core/utils/debug_log.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/streaming_answer.dart';

/// The terminal result of one provider stream.
sealed class ChatTurnOutcome {
  const ChatTurnOutcome();
}

/// A finished answer that should be appended as a normal bubble.
final class ChatTurnAnswer extends ChatTurnOutcome {
  const ChatTurnAnswer({
    required this.text,
    required this.reasoning,
    required this.truncated,
    this.notice,
    this.promptTokens,
    this.completionTokens,
  });

  final String text;
  final String reasoning;
  final bool truncated;
  final ChatNotice? notice;
  final int? promptTokens;
  final int? completionTokens;
}

/// A failed turn that should be appended as an error bubble.
final class ChatTurnFailure extends ChatTurnOutcome {
  const ChatTurnFailure({required this.message, required this.code});

  final String message;
  final ChatErrorCode code;
}

/// Runs one provider stream to its terminal outcome.
///
/// Owns the subscription, the accumulated [GatewayStreamCapture] and the live
/// streaming bubble. It never touches [ChatState] or the disk: the notifier
/// applies the returned outcome exactly once.
class ChatTurnRunner {
  /// The gateway request currently in flight.
  final ActiveRequest<AiEvent> _activeGateway = ActiveRequest<AiEvent>();

  bool get isRunning => _activeGateway.isRunning;

  /// Stops the running stream, keeping what arrived. Returns its request id.
  int? stop() => _activeGateway.stop();

  /// Runs a gateway stream to its terminal outcome.
  Future<ChatTurnOutcome?> runGateway(
    Stream<AiEvent> Function() open, {
    required String conversationId,
    required int requestId,
    required bool Function() abandoned,
    required StreamingAnswerNotifier streaming,
    required void Function() clearStreaming,
  }) async {
    final capture = GatewayStreamCapture();
    final finished = Completer<void>();
    streaming.start(conversationId, requestId);

    try {
      final subscription = _listenGateway(
        open(),
        requestId: requestId,
        capture: capture,
        finished: finished,
        streaming: streaming,
        abandoned: abandoned,
        clearStreaming: clearStreaming,
      );
      _activeGateway.attach(subscription, requestId, finished);
      await finished.future;

      if (!_activeGateway.owns(subscription)) return null;
      _activeGateway.release();

      if (abandoned()) {
        clearStreaming();
        return null;
      }
      return _outcomeGateway(capture);
    } on AiErrorException catch (error) {
      if (abandoned()) {
        clearStreaming();
        return null;
      }
      return ChatTurnFailure(
        message: error.error.safeMessage,
        code: error.error.kind.asChatErrorCode,
      );
    } catch (error, stackTrace) {
      debugLog('Chat gateway request failed', error, stackTrace);
      if (abandoned()) {
        clearStreaming();
        return null;
      }
      return const ChatTurnFailure(message: '', code: ChatErrorCode.unknown);
    }
  }

  /// Classifies a gateway stream that ended without throwing.
  ChatTurnOutcome _outcomeGateway(GatewayStreamCapture capture) {
    final failure = capture.gatewayError;
    if (failure != null) {
      return ChatTurnFailure(
        message: failure.safeMessage,
        code: failure.kind.asChatErrorCode,
      );
    }
    if (capture.text.trim().isEmpty) {
      return ChatTurnFailure(
        message: '',
        code:
            capture.finishReason == 'length' && capture.reasoningText.isNotEmpty
                ? ChatErrorCode.reasoningBudget
                : ChatErrorCode.unknown,
      );
    }
    return ChatTurnAnswer(
      text: capture.text,
      reasoning: capture.reasoningText,
      truncated:
          capture.truncated ||
          !capture.doneSeen ||
          capture.finishReason == 'length',
      notice:
          capture.notice == AiNoticeKind.contentFilter
              ? const ChatNotice(ChatNoticeKind.contentFilter)
              : null,
      promptTokens: capture.promptTokens,
      completionTokens: capture.completionTokens,
    );
  }

  StreamSubscription<AiEvent> _listenGateway(
    Stream<AiEvent> events, {
    required int requestId,
    required GatewayStreamCapture capture,
    required Completer<void> finished,
    required StreamingAnswerNotifier streaming,
    required bool Function() abandoned,
    required void Function() clearStreaming,
  }) {
    late final StreamSubscription<AiEvent> subscription;
    subscription = events.listen(
      (AiEvent event) {
        if (abandoned()) {
          clearStreaming();
          unawaited(subscription.cancel());
          if (!finished.isCompleted) finished.complete();
          return;
        }
        capture.consume(event);
        streaming.update(
          requestId,
          text: capture.text,
          reasoning: capture.reasoningText,
        );
        if (event is AiFinished || event is AiFailure) {
          unawaited(subscription.cancel());
          if (!finished.isCompleted) finished.complete();
        }
      },
      onError: (Object error, StackTrace stackTrace) {
        capture.gatewayError =
            error is AiErrorException
                ? error.error
                : const AiError(AiErrorKind.unknown);
        if (!finished.isCompleted) finished.complete();
      },
      onDone: () {
        if (!finished.isCompleted) finished.complete();
      },
      cancelOnError: true,
    );
    return subscription;
  }
}

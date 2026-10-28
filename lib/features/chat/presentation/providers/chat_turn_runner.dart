import 'dart:async';

import 'package:chat_ai_app/core/ai/domain/ai_service.dart';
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
  });

  final String text;
  final String reasoning;
  final bool truncated;
}

/// A failed turn that should be appended as an error bubble.
final class ChatTurnFailure extends ChatTurnOutcome {
  const ChatTurnFailure({required this.message, required this.code});

  final String message;
  final ChatErrorCode code;
}

/// Runs one provider stream to its terminal outcome.
///
/// Owns the subscription, the accumulated [StreamCapture] and the live
/// streaming bubble. It never touches [ChatState] or the disk: the notifier
/// applies the returned outcome exactly once.
class ChatTurnRunner {
  /// The request currently in flight, if any, with its epoch and completer.
  final ActiveRequest _active = ActiveRequest();

  bool get isRunning => _active.isRunning;

  /// Stops the running stream, keeping what arrived. Returns its request id.
  int? stop() => _active.stop();

  /// Runs [open] to completion and classifies its terminal result.
  ///
  /// Returns `null` when the turn was abandoned or already finalized out of
  /// band (stop/clear/delete): the caller must do nothing then.
  Future<ChatTurnOutcome?> run(
    Stream<AiStreamEvent> Function() open, {
    required String conversationId,
    required int requestId,
    required bool Function() abandoned,
    required StreamingAnswerNotifier streaming,
    required void Function() clearStreaming,
  }) async {
    final capture = StreamCapture();
    final finished = Completer<void>();
    streaming.start(conversationId, requestId);

    try {
      final subscription = _listen(
        open(),
        requestId: requestId,
        capture: capture,
        finished: finished,
        streaming: streaming,
        abandoned: abandoned,
        clearStreaming: clearStreaming,
      );
      _active.attach(subscription, requestId, finished);
      await finished.future;

      if (!_active.owns(subscription)) {
        // stop()/clear()/delete already finalized this turn.
        return null;
      }
      _active.release();

      if (abandoned()) {
        clearStreaming();
        return null;
      }
      return _outcome(capture);
    } on AiException catch (error) {
      if (abandoned()) {
        clearStreaming();
        return null;
      }
      return ChatTurnFailure(
        message: error.message,
        code: error.type.asChatErrorCode,
      );
    } catch (error, stackTrace) {
      debugLog('Chat request failed', error, stackTrace);
      if (abandoned()) {
        clearStreaming();
        return null;
      }
      return const ChatTurnFailure(message: '', code: ChatErrorCode.unknown);
    }
  }

  /// Classifies a stream that ended without throwing.
  ChatTurnOutcome _outcome(StreamCapture capture) {
    final AiException? aiFailure = capture.aiFailure;
    if (aiFailure != null) {
      return ChatTurnFailure(
        message: aiFailure.message,
        code: aiFailure.type.asChatErrorCode,
      );
    }
    if (capture.otherFailure != null) {
      return const ChatTurnFailure(message: '', code: ChatErrorCode.unknown);
    }
    if (capture.text.trim().isEmpty) {
      // Reasoning models can burn the whole budget and return no answer; that
      // is a budget problem, not a crash.
      return ChatTurnFailure(
        message: '',
        // Only the token-budget stop is a budget failure; a clean 'stop'
        // with reasoning but no content is an unknown provider quirk.
        code:
            capture.finishReason == 'length' && capture.reasoningText.isNotEmpty
                ? ChatErrorCode.reasoningBudget
                : ChatErrorCode.unknown,
      );
    }
    return ChatTurnAnswer(
      text: capture.text,
      reasoning: capture.reasoningText,
      // `length` is the provider's own budget stop; a stream that ended
      // without a terminal frame was cut off mid-answer.
      truncated:
          capture.truncated ||
          !capture.doneSeen ||
          capture.finishReason == 'length',
    );
  }

  /// Wires the provider stream into [capture] and the streaming bubble.
  ///
  /// The subscription is a local so a newer request that replaced the active
  /// one can never be cancelled by this one.
  StreamSubscription<AiStreamEvent> _listen(
    Stream<AiStreamEvent> events, {
    required int requestId,
    required StreamCapture capture,
    required Completer<void> finished,
    required StreamingAnswerNotifier streaming,
    required bool Function() abandoned,
    required void Function() clearStreaming,
  }) {
    late final StreamSubscription<AiStreamEvent> subscription;
    subscription = events.listen(
      (event) {
        if (abandoned()) {
          clearStreaming();
          unawaited(subscription.cancel());
          if (!finished.isCompleted) finished.complete();
          return;
        }
        // Accumulate BEFORE the done check: the terminal event can carry the
        // last deltas, and dropping them truncates the answer by a word.
        capture.consume(event);
        // Mirror every delta into the live bubble, including the terminal one:
        // stop() builds the partial answer from the bubble, so a stop that
        // lands at the terminal boundary must see the last delta.
        streaming.update(
          requestId,
          text: capture.text,
          reasoning: capture.reasoningText,
        );
        if (event.done) {
          // A provider may keep the socket open after its terminal event; the
          // old `await for` broke out and cancelled it, so do the same.
          unawaited(subscription.cancel());
          if (!finished.isCompleted) finished.complete();
          return;
        }
      },
      onError: (Object error, StackTrace stackTrace) {
        capture.fail(error);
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

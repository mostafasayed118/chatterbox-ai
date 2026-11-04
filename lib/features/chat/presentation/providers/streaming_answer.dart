import 'dart:async';

import 'package:chat_ai_app/core/ai/domain/ai_error.dart';
import 'package:chat_ai_app/core/ai/domain/ai_service.dart';
import 'package:chat_ai_app/core/ai/domain/ai_types.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The answer currently arriving for one thread.
///
/// Kept outside [ChatState] so a token updates only the streaming bubble
/// instead of rebuilding the whole transcript on every chunk.
@immutable
class StreamingAnswer {
  const StreamingAnswer({
    required this.conversationId,
    required this.requestId,
    this.text = '',
    this.reasoning = '',
  });

  /// The thread this answer belongs to.
  final String conversationId;

  /// Identifies the request that owns this bubble. A late stream from an older
  /// request must never update or clear a newer request's bubble.
  final int requestId;

  final String text;
  final String reasoning;

  /// Nothing visible has arrived yet, so the UI shows no bubble.
  bool get isEmpty => text.isEmpty && reasoning.isEmpty;

  StreamingAnswer copyWith({String? text, String? reasoning}) {
    return StreamingAnswer(
      conversationId: conversationId,
      requestId: requestId,
      text: text ?? this.text,
      reasoning: reasoning ?? this.reasoning,
    );
  }
}

/// Owns the single in-flight answer. There is at most one request at a time.
class StreamingAnswerNotifier extends Notifier<StreamingAnswer?> {
  @override
  StreamingAnswer? build() => null;

  void start(String conversationId, int requestId) {
    state = StreamingAnswer(
      conversationId: conversationId,
      requestId: requestId,
    );
  }

  /// Applies deltas only while [requestId] still owns the bubble.
  void update(int requestId, {String? text, String? reasoning}) {
    final StreamingAnswer? current = state;
    if (current == null || current.requestId != requestId) return;
    final StreamingAnswer next = current.copyWith(
      text: text,
      reasoning: reasoning,
    );
    if (next.text == current.text && next.reasoning == current.reasoning) {
      return;
    }
    state = next;
  }

  /// Clears the answer. With an id, only that thread's answer is cleared, and
  /// with a request id only the matching epoch, so abandoning an old request
  /// cannot wipe a newer one.
  void clear({String? conversationId, int? requestId}) {
    final StreamingAnswer? current = state;
    if (current == null) return;
    if (conversationId != null && current.conversationId != conversationId) {
      return;
    }
    if (requestId != null && current.requestId != requestId) return;
    state = null;
  }
}

final streamingAnswerProvider =
    NotifierProvider<StreamingAnswerNotifier, StreamingAnswer?>(
      StreamingAnswerNotifier.new,
    );

/// Buffers one streamed answer and records its terminal signal.
class StreamCapture {
  final StringBuffer _content = StringBuffer();
  final StringBuffer _reasoning = StringBuffer();
  String? finishReason;
  AiException? aiFailure;
  Object? otherFailure;

  /// Whether the stream delivered any terminal event at all.
  bool doneSeen = false;

  /// Whether the terminal event said the connection was cut off.
  bool truncated = false;

  String get text => _content.toString();
  String get reasoningText => _reasoning.toString();

  void consume(AiStreamEvent event) {
    if (event.reasoningDelta.isNotEmpty) _reasoning.write(event.reasoningDelta);
    if (event.contentDelta.isNotEmpty) _content.write(event.contentDelta);
    final String? reason = event.finishReason;
    if (reason != null && reason.isNotEmpty) finishReason = reason;
    if (event.done) {
      doneSeen = true;
      if (event.truncated) truncated = true;
    }
  }

  void fail(Object error) {
    if (error is AiException) {
      aiFailure = error;
    } else {
      otherFailure = error;
    }
  }
}

/// Buffers one gateway stream and records its terminal signal.
class GatewayStreamCapture {
  final StringBuffer _content = StringBuffer();
  final StringBuffer _reasoning = StringBuffer();
  String? finishReason;
  AiError? gatewayError;
  AiNoticeKind? notice;

  bool doneSeen = false;
  bool truncated = false;

  String get text => _content.toString();
  String get reasoningText => _reasoning.toString();

  void consume(AiEvent event) {
    switch (event) {
      case AiDelta(:final String content, :final String reasoning):
        _content.write(content);
        _reasoning.write(reasoning);
      case AiUsage():
        break;
      case AiFinished(:final String? finishReason, :final bool truncated):
        doneSeen = true;
        this.truncated = truncated;
        this.finishReason = finishReason;
      case AiNotice(:final AiNoticeKind kind):
        if (kind == AiNoticeKind.contextTrimmed) notice = kind;
        if (kind == AiNoticeKind.contentFilter) notice = kind;
      case AiFailure(:final AiError error):
        gatewayError = error;
    }
  }
}

/// The one request that may be running: its subscription, epoch and the
/// completer that releases the awaiting caller.
class ActiveRequest<T> {
  StreamSubscription<T>? _subscription;
  Completer<void>? _done;
  int? _requestId;

  bool get isRunning => _subscription != null || _done != null;

  /// Makes [subscription] the current request.
  ///
  /// A request that is still running is stopped first: otherwise its
  /// subscription would keep streaming into a bubble that no longer owns it
  /// and its awaiting caller would never be released.
  void attach(
    StreamSubscription<T> subscription,
    int requestId,
    Completer<void> done,
  ) {
    if (isRunning) stop();
    _subscription = subscription;
    _requestId = requestId;
    _done = done;
  }

  /// Whether [subscription] is still the current request.
  bool owns(StreamSubscription<T> subscription) =>
      identical(_subscription, subscription);

  /// Forgets the current request without cancelling it.
  int? release() {
    final int? id = _requestId;
    _subscription = null;
    _done = null;
    _requestId = null;
    return id;
  }

  /// Cancels the current request, releases the caller and returns its epoch.
  int? stop() {
    final StreamSubscription<T>? subscription = _subscription;
    final Completer<void>? done = _done;
    final int? id = release();
    if (subscription != null) unawaited(subscription.cancel());
    if (done != null && !done.isCompleted) done.complete();
    return id;
  }
}

/// Maps a gateway failure onto the code the UI localizes.
extension AiErrorKindChatCode on AiErrorKind {
  ChatErrorCode get asChatErrorCode => switch (this) {
    AiErrorKind.notConfigured => ChatErrorCode.notConfigured,
    AiErrorKind.network => ChatErrorCode.network,
    AiErrorKind.timeout => ChatErrorCode.timeout,
    AiErrorKind.unauthorized => ChatErrorCode.unauthorized,
    AiErrorKind.rateLimited => ChatErrorCode.rateLimited,
    AiErrorKind.outOfCredits => ChatErrorCode.outOfCredits,
    AiErrorKind.invalidRequest => ChatErrorCode.invalidRequest,
    AiErrorKind.contextLength => ChatErrorCode.contextLength,
    AiErrorKind.contentFilter => ChatErrorCode.contentFilter,
    AiErrorKind.server => ChatErrorCode.server,
    AiErrorKind.canceled => ChatErrorCode.unknown,
    AiErrorKind.unknown => ChatErrorCode.unknown,
  };
}

/// Maps the pre-rewrite failure onto the code the UI localizes.
extension AiErrorChatCode on AiErrorType {
  ChatErrorCode get asChatErrorCode => switch (this) {
    AiErrorType.notConfigured => ChatErrorCode.notConfigured,
    AiErrorType.network => ChatErrorCode.network,
    AiErrorType.unauthorized => ChatErrorCode.unauthorized,
    AiErrorType.rateLimited => ChatErrorCode.rateLimited,
    AiErrorType.invalidRequest => ChatErrorCode.invalidRequest,
    AiErrorType.server => ChatErrorCode.server,
    AiErrorType.unknown => ChatErrorCode.unknown,
  };
}

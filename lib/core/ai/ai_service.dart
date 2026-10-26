import 'ai_model.dart';

/// Defaults shared by every [AiService] implementation.
abstract final class AiDefaults {
  /// Token budget for one completion.
  static const int maxTokens = 1024;
}

/// Failure categories surfaced to the UI.
///
/// Every transport or protocol problem is mapped onto one of these so the
/// chat screen can react per category instead of showing a generic failure.
enum AiErrorType {
  /// No API key configured yet.
  notConfigured,

  /// DNS failure, socket error, timeout - the request never reached the API.
  network,

  /// 401 / 403 - the key is missing, wrong or revoked.
  unauthorized,

  /// 429 - too many requests.
  rateLimited,

  /// 4xx other than auth/rate-limit - the request was malformed.
  invalidRequest,

  /// 5xx - the provider failed.
  server,

  /// Anything that could not be classified.
  unknown,
}

/// A failed AI call.
class AiException implements Exception {
  const AiException(this.type, this.message);

  final AiErrorType type;
  final String message;

  @override
  String toString() => 'AiException(${type.name}): $message';
}

/// One message in the conversation sent to the provider.
class AiTurn {
  const AiTurn({required this.role, required this.content});

  /// `system`, `user` or `assistant`.
  final String role;
  final String content;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AiTurn && other.role == role && other.content == content);

  @override
  int get hashCode => Object.hash(role, content);

  @override
  String toString() => 'AiTurn($role)';
}

/// The result of a completion request.
class AiReply {
  const AiReply({
    required this.content,
    this.reasoning,
    this.finishReason,
    this.promptTokens,
    this.completionTokens,
  });

  /// The assistant's answer. May be empty when the provider only produced
  /// reasoning and the token budget ran out.
  final String content;

  /// Chain-of-thought text when the model exposes `reasoning_content`.
  final String? reasoning;

  /// Provider `finish_reason`, e.g. `stop` or `length`.
  final String? finishReason;

  final int? promptTokens;
  final int? completionTokens;

  @override
  String toString() => 'AiReply(content: ${content.length} chars)';
}

/// One incremental piece of a streamed completion.
class AiStreamEvent {
  const AiStreamEvent({
    this.contentDelta = '',
    this.reasoningDelta = '',
    this.done = false,
    this.finishReason,
    this.truncated = false,
  });

  /// Text appended to the visible answer.
  final String contentDelta;

  /// Text appended to the chain-of-thought.
  final String reasoningDelta;

  /// True for the terminal event.
  final bool done;

  /// Provider `finish_reason`, when the provider reported one.
  final String? finishReason;

  /// The connection ended without the provider's terminal frame, so the
  /// answer was cut off rather than finished.
  final bool truncated;

  @override
  String toString() =>
      'AiStreamEvent(+${contentDelta.length}, done: $done'
      '${truncated ? ', truncated' : ''})';
}

/// Provider-agnostic AI backend.
abstract class AiService {
  /// Lists the models the current credentials can access.
  ///
  /// Throws [AiException] when the key is missing or the call fails.
  Future<List<AiModel>> listModels();

  /// Runs a completion over [history] using [modelId].
  ///
  /// Throws [AiException] on any failure.
  Future<AiReply> complete({
    required String modelId,
    required List<AiTurn> history,
    int maxTokens = AiDefaults.maxTokens,
  });

  /// Streams a completion over [history].
  ///
  /// The default implementation wraps [complete] in a single terminal event, so
  /// a provider (or a test fake) only has to override this when it really
  /// supports incremental output.
  Stream<AiStreamEvent> stream({
    required String modelId,
    required List<AiTurn> history,
    int maxTokens = AiDefaults.maxTokens,
  }) async* {
    final reply = await complete(
      modelId: modelId,
      history: history,
      maxTokens: maxTokens,
    );
    yield AiStreamEvent(
      contentDelta: reply.content,
      reasoningDelta: reply.reasoning ?? '',
      done: true,
      finishReason: reply.finishReason,
    );
  }

  /// Releases any resource held by the service.
  ///
  /// Called when the provider that owns this service is disposed.
  void dispose() {}
}

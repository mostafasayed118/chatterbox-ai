/// Failure categories surfaced by the new AI core.
enum AiErrorKind {
  notConfigured,
  network,
  timeout,
  unauthorized,
  rateLimited,
  outOfCredits,
  invalidRequest,
  contextLength,
  contentFilter,
  server,
  canceled,
  unknown,
}

/// A typed failure from the AI core.
///
/// [message] is the sanitized provider/debug text. [toString] deliberately
/// redacts key-shaped tokens so a logged error never leaks a credential.
final class AiError {
  const AiError(
    this.kind, {
    this.message = '',
    this.statusCode,
    this.providerCode,
    this.retryAfter,
    this.requestId,
  });

  final AiErrorKind kind;
  final String message;
  final int? statusCode;
  final String? providerCode;
  final Duration? retryAfter;
  final String? requestId;

  String get safeMessage => message
      .replaceAll(RegExp(r'(sk-|rv_)[A-Za-z0-9_\-]+'), '[redacted]')
      .replaceAll(RegExp(r'Bearer\s+\S+'), 'Bearer [redacted]');

  @override
  String toString() =>
      'AiError(${kind.name})${safeMessage.isEmpty ? '' : ': $safeMessage'}';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AiError &&
          other.kind == kind &&
          other.message == message &&
          other.statusCode == statusCode &&
          other.providerCode == providerCode &&
          other.retryAfter == retryAfter &&
          other.requestId == requestId);

  @override
  int get hashCode => Object.hash(
    kind,
    message,
    statusCode,
    providerCode,
    retryAfter,
    requestId,
  );
}

/// Thrown by [AiGateway] methods when a request cannot produce a reply.
final class AiErrorException implements Exception {
  const AiErrorException(this.error);

  final AiError error;

  @override
  String toString() => 'AiErrorException(${error.kind.name})';
}

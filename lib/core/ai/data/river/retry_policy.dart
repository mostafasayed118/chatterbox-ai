import 'dart:math' as math;

import '../../domain/ai_error.dart';

/// Bounded retry policy for transient transport and provider failures.
final class RetryPolicy {
  RetryPolicy({
    this.maxAttempts = 3,
    this.baseDelay = const Duration(seconds: 1),
    this.maxDelay = const Duration(seconds: 30),
    this.jitter = 0.2,
    math.Random? random,
  }) : random = random ?? math.Random();

  final int maxAttempts;
  final Duration baseDelay;
  final Duration maxDelay;

  /// Fractional jitter applied around the exponential backoff (0.2 = ±20%).
  final double jitter;
  final math.Random random;

  /// Whether [kind] is worth another attempt.
  bool shouldRetry(AiErrorKind kind) => switch (kind) {
    AiErrorKind.network ||
    AiErrorKind.timeout ||
    AiErrorKind.rateLimited ||
    AiErrorKind.server => true,
    _ => false,
  };

  /// The delay before [attempt] (1-based).
  ///
  /// A positive [retryAfter] wins, clamped to [maxDelay]. A malformed, zero or
  /// negative value falls back to bounded exponential backoff; an exhausted
  /// attempt returns [Duration.zero] and the caller must stop.
  Duration delayFor({required int attempt, Duration? retryAfter}) {
    if (attempt > maxAttempts) return Duration.zero;
    if (retryAfter != null && retryAfter > Duration.zero) {
      return retryAfter > maxDelay ? maxDelay : retryAfter;
    }

    final exponent = math.max(0, attempt - 1);
    final baseMs = baseDelay.inMilliseconds * math.pow(2, exponent).toDouble();
    final factor = 1 + (random.nextDouble() * 2 - 1) * jitter;
    final jitteredMs = (baseMs * factor).clamp(0, maxDelay.inMilliseconds);
    return Duration(milliseconds: jitteredMs.round());
  }
}

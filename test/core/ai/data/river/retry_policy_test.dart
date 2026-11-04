import 'dart:math';

import 'package:chat_ai_app/core/ai/data/river/retry_policy.dart';
import 'package:chat_ai_app/core/ai/domain/ai_error.dart';
import 'package:flutter_test/flutter_test.dart';

RetryPolicy _policy({int maxAttempts = 3}) => RetryPolicy(
  maxAttempts: maxAttempts,
  baseDelay: const Duration(seconds: 1),
  maxDelay: const Duration(seconds: 30),
  jitter: 0.2,
  random: Random(7),
);

void main() {
  test('retries only transient failures', () {
    final policy = _policy();
    expect(policy.shouldRetry(AiErrorKind.network), isTrue);
    expect(policy.shouldRetry(AiErrorKind.timeout), isTrue);
    expect(policy.shouldRetry(AiErrorKind.rateLimited), isTrue);
    expect(policy.shouldRetry(AiErrorKind.server), isTrue);

    expect(policy.shouldRetry(AiErrorKind.unauthorized), isFalse);
    expect(policy.shouldRetry(AiErrorKind.outOfCredits), isFalse);
    expect(policy.shouldRetry(AiErrorKind.invalidRequest), isFalse);
    expect(policy.shouldRetry(AiErrorKind.contextLength), isFalse);
    expect(policy.shouldRetry(AiErrorKind.canceled), isFalse);
  });

  test('the first backoff stays inside the jitter band', () {
    final delay = _policy().delayFor(attempt: 1);
    expect(delay.inMilliseconds, inInclusiveRange(800, 1200));
  });

  test('the third backoff stays inside the jitter band', () {
    final delay = _policy().delayFor(attempt: 3);
    expect(delay.inMilliseconds, inInclusiveRange(3200, 4800));
  });

  test('a positive Retry-After is honored', () {
    final delay = _policy().delayFor(
      attempt: 1,
      retryAfter: const Duration(seconds: 5),
    );
    expect(delay, const Duration(seconds: 5));
  });

  test('a zero Retry-After falls back to backoff, never zero', () {
    final delay = _policy().delayFor(attempt: 1, retryAfter: Duration.zero);
    expect(delay.inMilliseconds, inInclusiveRange(800, 1200));
  });

  test('an oversized Retry-After is clamped to the maximum', () {
    final delay = _policy().delayFor(
      attempt: 1,
      retryAfter: const Duration(hours: 1),
    );
    expect(delay, const Duration(seconds: 30));
  });

  test('an exhausted attempt returns zero', () {
    expect(_policy().delayFor(attempt: 4), Duration.zero);
  });
}

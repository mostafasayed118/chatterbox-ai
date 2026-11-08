import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The provider-reported usage of the most recent request.
typedef UsageSnapshot = ({int? promptTokens, int? completionTokens});

/// Holds the last request's token usage for the meter above the composer.
///
/// Session-only: it describes the request the user just made, not history.
class UsageMeterNotifier extends Notifier<UsageSnapshot?> {
  @override
  UsageSnapshot? build() => null;

  void report({int? promptTokens, int? completionTokens}) {
    if (promptTokens == null && completionTokens == null) return;
    state = (promptTokens: promptTokens, completionTokens: completionTokens);
  }

  void clear() => state = null;
}

final usageMeterProvider = NotifierProvider<UsageMeterNotifier, UsageSnapshot?>(
  UsageMeterNotifier.new,
);

/// `999`, `1.0K`, `12.3K`, `1.2M`.
String formatTokenCount(int value) {
  if (value >= 1000000) return '${(value / 1000000).toStringAsFixed(1)}M';
  if (value >= 1000) return '${(value / 1000).toStringAsFixed(1)}K';
  return '$value';
}

/// Prompt tokens against the budget, then the reply size when known.
String usageSummary({
  required int? promptTokens,
  required int? completionTokens,
  required int budgetTokens,
}) {
  final reply =
      completionTokens == null ? null : formatTokenCount(completionTokens);
  if (promptTokens == null) return reply ?? '';
  final prompt =
      '${formatTokenCount(promptTokens)} / '
      '${formatTokenCount(budgetTokens)}';
  return reply == null ? prompt : '$prompt · $reply';
}

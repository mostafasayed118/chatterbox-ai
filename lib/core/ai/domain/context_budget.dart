import 'ai_types.dart';

/// How much history the request may carry.
enum ContextPolicy { auto, full, custom }

/// The result of trimming a conversation for one request.
final class ContextPlan {
  const ContextPlan({
    required this.messages,
    required this.droppedCount,
    required this.estimatedTokens,
    required this.newestExceedsBudget,
  });

  final List<AiMessage> messages;
  final int droppedCount;
  final int estimatedTokens;
  final bool newestExceedsBudget;
}

/// Conservative token estimate: roughly 3.2 UTF-16 units per token, plus a
/// small per-message overhead and a flat cost for an image.
int estimateTokens(Iterable<AiMessage> messages) {
  var total = 0;
  for (final message in messages) {
    total += 4;
    for (final part in message.parts) {
      switch (part) {
        case TextPart(:final String text):
          total += (text.length / 3.2).ceil();
        case ImagePart():
          total += 1000;
      }
    }
  }
  return total;
}

/// Keeps the newest messages that fit [budgetTokens].
///
/// Leading system messages are always kept. The newest non-system message is
/// kept even when it alone exceeds the budget, so a large prompt is never
/// silently dropped; [ContextPlan.newestExceedsBudget] reports that case.
ContextPlan planContext({
  required List<AiMessage> messages,
  required ContextPolicy policy,
  required int budgetTokens,
}) {
  if (messages.isEmpty) {
    return const ContextPlan(
      messages: <AiMessage>[],
      droppedCount: 0,
      estimatedTokens: 0,
      newestExceedsBudget: false,
    );
  }

  final int estimated = estimateTokens(messages);
  if (policy == ContextPolicy.full) {
    return ContextPlan(
      messages: List<AiMessage>.unmodifiable(messages),
      droppedCount: 0,
      estimatedTokens: estimated,
      newestExceedsBudget: false,
    );
  }

  var systemEnd = 0;
  while (systemEnd < messages.length &&
      messages[systemEnd].role == AiRole.system) {
    systemEnd++;
  }
  final systemMessages = messages.sublist(0, systemEnd);
  final nonSystem = messages.sublist(systemEnd);

  if (nonSystem.isEmpty) {
    return ContextPlan(
      messages: List<AiMessage>.unmodifiable(systemMessages),
      droppedCount: 0,
      estimatedTokens: estimated,
      newestExceedsBudget: false,
    );
  }

  var total = estimateTokens(systemMessages);
  final kept = <AiMessage>[];
  var newestExceeds = false;

  for (var i = nonSystem.length - 1; i >= 0; i--) {
    final message = nonSystem[i];
    final cost = estimateTokens(<AiMessage>[message]);
    final isNewest = kept.isEmpty;
    if (!isNewest && total + cost > budgetTokens) break;
    if (isNewest && total + cost > budgetTokens) newestExceeds = true;
    total += cost;
    kept.add(message);
  }

  final result = <AiMessage>[...systemMessages, ...kept.reversed];

  return ContextPlan(
    messages: List<AiMessage>.unmodifiable(result),
    droppedCount: nonSystem.length - kept.length,
    estimatedTokens: total,
    newestExceedsBudget: newestExceeds,
  );
}

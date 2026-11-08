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

/// Who produced a chat message.
enum MessageRole { user, assistant }

/// Synthetic errors the app itself produces, as opposed to free text that came
/// back from the provider. The chat layer has no `BuildContext`, so it tags the
/// failure and the UI renders the localized copy.
enum ChatErrorCode {
  /// No API key is configured.
  notConfigured,

  /// The request never reached the provider.
  network,

  /// The key is missing, wrong or revoked.
  unauthorized,

  /// Too many requests.
  rateLimited,

  /// The request was rejected as malformed.
  invalidRequest,

  /// The provider failed.
  server,

  /// A reasoning model burned its whole token budget and returned no answer.
  reasoningBudget,

  /// Anything the app could not classify.
  unknown,
}

/// Delivery state of a chat message.
enum MessageStatus {
  /// Delivered normally.
  sent,

  /// The request failed; [Message.error] explains why.
  error,
}

/// A single chat message.
///
/// [text] is the visible body. For assistant messages [reasoning] may hold the
/// provider's chain-of-thought when the model exposes it separately.
class Message {
  const Message({
    required this.text,
    required this.role,
    this.status = MessageStatus.sent,
    this.reasoning,
    this.error,
    this.errorCode,
    this.truncated = false,
  });

  final String text;
  final MessageRole role;
  final MessageStatus status;

  /// Chain-of-thought text, when the provider returned it separately.
  final String? reasoning;

  /// Human readable failure description for [MessageStatus.error].
  final String? error;

  /// Set when the failure was produced by the app rather than the provider.
  final ChatErrorCode? errorCode;

  /// True when the provider stopped at its token budget (`finish_reason:
  /// length`), so the answer is visibly incomplete.
  final bool truncated;

  bool get isUser => role == MessageRole.user;

  bool get isError => status == MessageStatus.error;

  Message copyWith({
    String? text,
    MessageRole? role,
    MessageStatus? status,
    String? reasoning,
    String? error,
    ChatErrorCode? errorCode,
    bool? truncated,
    bool clearReasoning = false,
    bool clearError = false,
  }) {
    return Message(
      text: text ?? this.text,
      role: role ?? this.role,
      status: status ?? this.status,
      reasoning: clearReasoning ? null : (reasoning ?? this.reasoning),
      error: clearError ? null : (error ?? this.error),
      errorCode: clearError ? null : (errorCode ?? this.errorCode),
      truncated: truncated ?? this.truncated,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Message &&
          other.text == text &&
          other.role == role &&
          other.status == status &&
          other.reasoning == reasoning &&
          other.error == error &&
          other.errorCode == errorCode &&
          other.truncated == truncated);

  @override
  int get hashCode =>
      Object.hash(text, role, status, reasoning, error, errorCode, truncated);

  @override
  String toString() =>
      'Message(${role.name}, ${status.name}, ${text.length} chars'
      '${truncated ? ', truncated' : ''})';
}

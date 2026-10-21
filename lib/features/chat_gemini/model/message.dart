/// Who produced a chat message.
enum MessageRole { user, assistant }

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
  });

  final String text;
  final MessageRole role;
  final MessageStatus status;

  /// Chain-of-thought text, when the provider returned it separately.
  final String? reasoning;

  /// Human readable failure description for [MessageStatus.error].
  final String? error;

  bool get isUser => role == MessageRole.user;

  bool get isError => status == MessageStatus.error;

  Message copyWith({
    String? text,
    MessageRole? role,
    MessageStatus? status,
    String? reasoning,
    String? error,
    bool clearReasoning = false,
    bool clearError = false,
  }) {
    return Message(
      text: text ?? this.text,
      role: role ?? this.role,
      status: status ?? this.status,
      reasoning: clearReasoning ? null : (reasoning ?? this.reasoning),
      error: clearError ? null : (error ?? this.error),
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
          other.error == error);

  @override
  int get hashCode => Object.hash(text, role, status, reasoning, error);

  @override
  String toString() =>
      'Message(${role.name}, ${status.name}, ${text.length} chars)';
}

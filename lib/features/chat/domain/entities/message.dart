import 'package:flutter/foundation.dart';

import 'attachment.dart';

/// Who produced a chat message.
enum MessageRole { user, assistant }

/// Hard cap on the text of one user turn.
///
/// The composer and the edit dialog enforce it, and the chat provider refuses
/// an oversized replacement so a pasted novel can never reach the backend.
const int kMaxMessageChars = 8000;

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

  /// The provider account has no remaining credit.
  outOfCredits,

  /// The request timed out.
  timeout,

  /// The conversation exceeded the model context window.
  contextLength,

  /// The provider stopped the answer with a safety filter.
  contentFilter,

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
    this.attachments = const <Attachment>[],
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

  /// Files the user attached to this turn.
  final List<Attachment> attachments;

  bool get isUser => role == MessageRole.user;

  bool get isError => status == MessageStatus.error;

  /// Encodes this turn for storage. Optional fields are omitted when absent so
  /// the persisted shape stays identical to the legacy conversation record.
  Map<String, Object?> toJson() => <String, Object?>{
    'text': text,
    'role': role.name,
    'status': status.name,
    if (reasoning != null) 'reasoning': reasoning,
    if (error != null) 'error': error,
    if (errorCode != null) 'errorCode': errorCode!.name,
    if (truncated) 'truncated': true,
    if (attachments.isNotEmpty)
      'attachments': <Map<String, Object?>>[
        for (final Attachment attachment in attachments) attachment.toJson(),
      ],
  };

  /// Returns null when [json] is not a usable message, so one corrupt record
  /// is skipped instead of losing the whole conversation.
  ///
  /// Every optional field is type-checked: an int where a String was expected
  /// used to throw a TypeError and abort the whole load.
  static Message? fromJson(Object? json) {
    try {
      if (json is! Map) return null;
      final text = json['text'];
      final role = json['role'];
      if (text is! String || role is! String) return null;
      final rawReasoning = json['reasoning'];
      final rawError = json['error'];
      final rawCode = json['errorCode'];
      final rawAttachments = json['attachments'];
      return Message(
        text: text,
        role:
            role == MessageRole.assistant.name
                ? MessageRole.assistant
                : MessageRole.user,
        status:
            json['status'] == MessageStatus.error.name
                ? MessageStatus.error
                : MessageStatus.sent,
        reasoning: rawReasoning is String ? rawReasoning : null,
        error: rawError is String ? rawError : null,
        errorCode: rawCode is String ? _codeFromName(rawCode) : null,
        // An int, a string, or a missing key all mean "not truncated"; only a
        // literal true sets the flag.
        truncated: json['truncated'] == true,
        attachments:
            rawAttachments is List
                ? <Attachment>[
                  for (final Object? entry in rawAttachments)
                    if (Attachment.fromJson(entry) case final Attachment a) a,
                ]
                : const <Attachment>[],
      );
    } catch (_) {
      // A structurally wrong record is skipped, never fatal.
      return null;
    }
  }

  static ChatErrorCode? _codeFromName(String name) {
    for (final code in ChatErrorCode.values) {
      if (code.name == name) return code;
    }
    return null;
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
          other.truncated == truncated &&
          listEquals(other.attachments, attachments));

  @override
  int get hashCode => Object.hash(
    text,
    role,
    status,
    reasoning,
    error,
    errorCode,
    truncated,
    Object.hashAll(attachments),
  );

  @override
  String toString() =>
      'Message(${role.name}, ${status.name}, ${text.length} chars'
      '${truncated ? ', truncated' : ''})';
}

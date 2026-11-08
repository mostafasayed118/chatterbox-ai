import 'dart:typed_data';

import 'package:flutter/foundation.dart' show listEquals;

import 'ai_error.dart';

/// Who produced a message in the request.
enum AiRole { system, user, assistant }

/// One content part of an AI message.
sealed class AiPart {
  const AiPart();
}

/// Plain text content.
final class TextPart extends AiPart {
  const TextPart(this.text);

  final String text;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is TextPart && other.text == text);

  @override
  int get hashCode => text.hashCode;

  @override
  String toString() => 'TextPart(${text.length} chars)';
}

/// An image encoded for a vision-capable model.
final class ImagePart extends AiPart {
  const ImagePart({required this.bytes, required this.mime});

  final Uint8List bytes;
  final String mime;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ImagePart &&
          other.mime == mime &&
          listEquals(other.bytes, bytes));

  @override
  int get hashCode => Object.hash(mime, Object.hashAll(bytes));

  @override
  String toString() => 'ImagePart($mime, ${bytes.length} bytes)';
}

/// One message in an AI request.
final class AiMessage {
  const AiMessage({required this.role, required this.parts});

  AiMessage.text(this.role, String text) : parts = <AiPart>[TextPart(text)];

  final AiRole role;
  final List<AiPart> parts;

  String get plainText => parts.whereType<TextPart>().map((p) => p.text).join();

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AiMessage &&
          other.role == role &&
          listEquals(other.parts, parts));

  @override
  int get hashCode => Object.hash(role, Object.hashAll(parts));

  @override
  String toString() => 'AiMessage(${role.name}, ${parts.length} parts)';
}

/// Sampling and output controls for one request.
final class AiOptions {
  const AiOptions({
    this.maxTokens,
    this.temperature,
    this.topP,
    this.seed,
    this.stop,
  });

  final int? maxTokens;
  final double? temperature;
  final double? topP;
  final int? seed;
  final List<String>? stop;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AiOptions &&
          other.maxTokens == maxTokens &&
          other.temperature == temperature &&
          other.topP == topP &&
          other.seed == seed &&
          listEquals(other.stop, stop));

  @override
  int get hashCode => Object.hash(
    maxTokens,
    temperature,
    topP,
    seed,
    Object.hashAll(stop ?? const []),
  );

  @override
  String toString() => 'AiOptions(maxTokens: $maxTokens)';
}

/// One completion request.
final class AiRequest {
  const AiRequest({
    required this.modelId,
    required this.messages,
    this.options = const AiOptions(),
    this.stream = true,
  });

  final String modelId;
  final List<AiMessage> messages;
  final AiOptions options;
  final bool stream;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AiRequest &&
          other.modelId == modelId &&
          listEquals(other.messages, messages) &&
          other.options == options &&
          other.stream == stream);

  @override
  int get hashCode =>
      Object.hash(modelId, Object.hashAll(messages), options, stream);

  @override
  String toString() => 'AiRequest($modelId, ${messages.length} messages)';
}

/// One event emitted by a streamed completion.
sealed class AiEvent {
  const AiEvent();
}

/// New visible text and/or reasoning text.
final class AiDelta extends AiEvent {
  const AiDelta({this.content = '', this.reasoning = ''});

  final String content;
  final String reasoning;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AiDelta &&
          other.content == content &&
          other.reasoning == reasoning);

  @override
  int get hashCode => Object.hash(content, reasoning);

  @override
  String toString() =>
      'AiDelta(+${content.length} chars, +${reasoning.length} reasoning)';
}

/// Provider-reported token usage for the request.
final class AiUsage extends AiEvent {
  const AiUsage({this.promptTokens, this.completionTokens});

  final int? promptTokens;
  final int? completionTokens;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AiUsage &&
          other.promptTokens == promptTokens &&
          other.completionTokens == completionTokens);

  @override
  int get hashCode => Object.hash(promptTokens, completionTokens);

  @override
  String toString() =>
      'AiUsage(prompt: $promptTokens, completion: $completionTokens)';
}

/// Terminal event for a streamed answer.
final class AiFinished extends AiEvent {
  const AiFinished({this.finishReason, this.truncated = false});

  final String? finishReason;
  final bool truncated;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AiFinished &&
          other.finishReason == finishReason &&
          other.truncated == truncated);

  @override
  int get hashCode => Object.hash(finishReason, truncated);

  @override
  String toString() =>
      'AiFinished(${finishReason ?? 'stop'}, truncated: $truncated)';
}

/// Non-fatal notices the UI can render without a modal.
enum AiNoticeKind {
  retrying,
  contextTrimmed,
  length,
  contentFilter,
  parseError,
  partialPreserved,
}

/// A non-fatal event in the stream.
final class AiNotice extends AiEvent {
  const AiNotice(this.kind, {this.detail});

  final AiNoticeKind kind;
  final String? detail;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AiNotice && other.kind == kind && other.detail == detail);

  @override
  int get hashCode => Object.hash(kind, detail);

  @override
  String toString() =>
      'AiNotice(${kind.name}${detail == null ? '' : ': $detail'})';
}

/// A terminal failure event. The caller persists any deltas received before it.
final class AiFailure extends AiEvent {
  const AiFailure(this.error);

  final AiError error;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is AiFailure && other.error == error);

  @override
  int get hashCode => error.hashCode;

  @override
  String toString() => 'AiFailure(${error.kind.name})';
}

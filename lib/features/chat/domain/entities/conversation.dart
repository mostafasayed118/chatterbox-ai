import 'dart:convert';

import 'package:chat_ai_app/features/chat/domain/entities/message.dart';

/// One saved chat thread.
class Conversation {
  const Conversation({
    required this.id,
    required this.messages,
    required this.updatedAtMs,
    this.title,
    this.systemPrompt,
  });

  /// Stable identifier, unique per thread.
  final String id;

  /// User-facing title, derived from the first user message.
  final String? title;

  /// Extra instructions that apply only to this thread, prepended after the
  /// global system prompt.
  final String? systemPrompt;

  final List<Message> messages;

  /// Last time the thread changed, in milliseconds since the epoch.
  final int updatedAtMs;

  Conversation copyWith({
    String? title,
    String? systemPrompt,
    List<Message>? messages,
    int? updatedAtMs,
    bool clearTitle = false,
    bool clearSystemPrompt = false,
  }) {
    return Conversation(
      id: id,
      title: clearTitle ? null : (title ?? this.title),
      systemPrompt:
          clearSystemPrompt ? null : (systemPrompt ?? this.systemPrompt),
      messages: messages ?? this.messages,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
    );
  }

  /// Derives a title from the first user turn, capped so the list stays tidy.
  static String? titleFrom(List<Message> messages) {
    for (final message in messages) {
      if (!message.isUser) continue;
      final text = message.text.trim().replaceAll(RegExp(r'\s+'), ' ');
      if (text.isEmpty) continue;
      return _truncate(text);
    }
    return null;
  }

  /// Caps [text] at 48 UTF-16 units including the ellipsis without cutting a
  /// surrogate pair (an emoji would otherwise render as a replacement glyph).
  static String _truncate(String text) {
    const int maxLength = 48;
    if (text.length <= maxLength) return text;
    var end = maxLength - 1;
    final int last = text.codeUnitAt(end - 1);
    final int next = text.codeUnitAt(end);
    final bool splitsPair =
        last >= 0xD800 && last <= 0xDBFF && next >= 0xDC00 && next <= 0xDFFF;
    if (splitsPair) end--;
    return '${text.substring(0, end)}…';
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'title': title,
    'systemPrompt': systemPrompt,
    'updatedAtMs': updatedAtMs,
    'messages': <Object?>[for (final message in messages) message.toJson()],
  };

  /// Returns null when [json] is not a usable conversation, so one corrupt
  /// record cannot lose the whole history.
  static Conversation? fromJson(Object? json) {
    try {
      if (json is! Map) return null;
      final id = json['id'];
      if (id is! String || id.isEmpty) return null;

      final messages = <Message>[];
      final rawMessages = json['messages'];
      if (rawMessages is List) {
        for (final raw in rawMessages) {
          final message = Message.fromJson(raw);
          if (message == null) continue;
          messages.add(message);
        }
      }

      final title = json['title'];
      final systemPrompt = json['systemPrompt'];
      final updatedAtMs = json['updatedAtMs'];
      return Conversation(
        id: id,
        title: title is String && title.trim().isNotEmpty ? title : null,
        systemPrompt:
            systemPrompt is String && systemPrompt.trim().isNotEmpty
                ? systemPrompt
                : null,
        messages: List<Message>.unmodifiable(messages),
        // A missing or corrupt timestamp must be stable across launches: a
        // re-stamped record would jump to the top of the list every start.
        // Zero sorts it oldest instead.
        updatedAtMs: updatedAtMs is int ? updatedAtMs : 0,
      );
    } catch (_) {
      // A structurally wrong record is skipped, never fatal.
      return null;
    }
  }

  /// Encodes this thread for its own storage key.
  String encode() => jsonEncode(toJson());

  /// Decodes one stored thread, or null when the payload is unusable.
  static Conversation? decode(String raw) {
    try {
      return fromJson(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  /// Encodes a list for storage.
  static String encodeAll(List<Conversation> conversations) =>
      jsonEncode(<Object?>[for (final c in conversations) c.toJson()]);

  /// Decodes storage, silently dropping unusable records.
  static List<Conversation> decodeAll(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const <Conversation>[];
      return <Conversation>[
        for (final entry in decoded)
          if (Conversation.fromJson(entry) case final conversation?)
            conversation,
      ];
    } catch (_) {
      return const <Conversation>[];
    }
  }

  @override
  String toString() => 'Conversation($id, ${messages.length} messages)';
}

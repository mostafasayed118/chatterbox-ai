import 'dart:convert';

import 'package:chat_ai_app/features/chat_gemini/model/message.dart';

/// One saved chat thread.
class Conversation {
  const Conversation({
    required this.id,
    required this.messages,
    required this.updatedAtMs,
    this.title,
  });

  /// Stable identifier, unique per thread.
  final String id;

  /// User-facing title, derived from the first user message.
  final String? title;

  final List<Message> messages;

  /// Last time the thread changed, in milliseconds since the epoch.
  final int updatedAtMs;

  bool get isEmpty => messages.isEmpty;

  Conversation copyWith({
    String? id,
    String? title,
    List<Message>? messages,
    int? updatedAtMs,
  }) {
    return Conversation(
      id: id ?? this.id,
      title: title ?? this.title,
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
      return text.length <= 48 ? text : '${text.substring(0, 47)}…';
    }
    return null;
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'title': title,
    'updatedAtMs': updatedAtMs,
    'messages': <Object?>[
      for (final message in messages)
        <String, Object?>{
          'text': message.text,
          'role': message.role.name,
          'status': message.status.name,
          if (message.reasoning != null) 'reasoning': message.reasoning,
          if (message.error != null) 'error': message.error,
        },
    ],
  };

  /// Returns null when [json] is not a usable conversation, so one corrupt
  /// record cannot lose the whole history.
  static Conversation? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    if (id is! String || id.isEmpty) return null;
    final rawMessages = json['messages'];
    final messages = <Message>[];
    if (rawMessages is List) {
      for (final raw in rawMessages) {
        if (raw is! Map) continue;
        final text = raw['text'];
        final role = raw['role'];
        if (text is! String || role is! String) continue;
        messages.add(
          Message(
            text: text,
            role:
                role == MessageRole.assistant.name
                    ? MessageRole.assistant
                    : MessageRole.user,
            status:
                raw['status'] == MessageStatus.error.name
                    ? MessageStatus.error
                    : MessageStatus.sent,
            reasoning: raw['reasoning'] as String?,
            error: raw['error'] as String?,
          ),
        );
      }
    }
    final title = json['title'];
    final updatedAtMs = json['updatedAtMs'];
    return Conversation(
      id: id,
      title: title is String && title.trim().isNotEmpty ? title : null,
      messages: List<Message>.unmodifiable(messages),
      updatedAtMs:
          updatedAtMs is int
              ? updatedAtMs
              : DateTime.now().millisecondsSinceEpoch,
    );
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
    } on FormatException {
      return const <Conversation>[];
    }
  }

  @override
  String toString() => 'Conversation($id, ${messages.length} messages)';
}

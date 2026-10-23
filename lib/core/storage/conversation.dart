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
    bool clearTitle = false,
  }) {
    return Conversation(
      id: id ?? this.id,
      title: clearTitle ? null : (title ?? this.title),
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
          if (message.errorCode != null) 'errorCode': message.errorCode!.name,
          if (message.truncated) 'truncated': true,
        },
    ],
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
          if (raw is! Map) continue;
          final text = raw['text'];
          final role = raw['role'];
          if (text is! String || role is! String) continue;
          // Every optional field is type-checked. An int where a String was
          // expected used to throw a TypeError and abort the whole load.
          final rawReasoning = raw['reasoning'];
          final rawError = raw['error'];
          final rawCode = raw['errorCode'];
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
              reasoning: rawReasoning is String ? rawReasoning : null,
              error: rawError is String ? rawError : null,

              errorCode: rawCode is String ? _codeFromName(rawCode) : null,
              // An int, a string, or a missing key all mean "not truncated";
              // only a literal true sets the flag.
              truncated: raw['truncated'] == true,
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

import 'package:chat_ai_app/core/storage/data/database/app_database.dart' as db;
import 'package:chat_ai_app/core/storage/domain/field_cipher.dart';
import 'package:drift/drift.dart';
import '../../domain/entities/conversation.dart';
import '../../domain/entities/message.dart';
import '../../domain/ports/conversation_repository.dart';

/// Maps encrypted Drift rows to the chat domain and back.
final class ConversationMapper {
  const ConversationMapper(this._cipher);

  final FieldCipher _cipher;

  String titleAad(String id) => 'chatterbox.title.v1:$id';
  String textAad(String messageId) => 'chatterbox.message.text.v1:$messageId';
  String reasoningAad(String messageId) =>
      'chatterbox.message.reasoning.v1:$messageId';
  String errorAad(String messageId) => 'chatterbox.message.error.v1:$messageId';

  String decryptTitle(db.Conversation row) {
    final title = _cipher.openString(row.titleCipher, aad: titleAad(row.id));
    if (title == null) {
      throw const StorageFailure(
        'decrypt_failed',
        'The conversation title could not be decrypted.',
      );
    }
    return title;
  }

  Conversation toDomain(db.Conversation row, List<db.Message> rows) {
    return Conversation(
      id: row.id,
      title: decryptTitle(row),
      messages: rows.map(toMessage).toList(growable: false),
      updatedAtMs: row.updatedAt,
    );
  }

  Message toMessage(db.Message row) {
    final text = _cipher.openString(row.textCipher, aad: textAad(row.id));
    if (text == null) {
      throw const StorageFailure(
        'decrypt_failed',
        'A message could not be decrypted.',
      );
    }
    final reasoning =
        row.reasoningCipher == null
            ? null
            : _cipher.openString(
              row.reasoningCipher!,
              aad: reasoningAad(row.id),
            );
    if (row.reasoningCipher != null && reasoning == null) {
      throw const StorageFailure(
        'decrypt_failed',
        'A reasoning field could not be decrypted.',
      );
    }
    final error =
        row.errorMessage == null
            ? null
            : _cipher.openString(row.errorMessage!, aad: errorAad(row.id));
    if (row.errorMessage != null && error == null) {
      throw const StorageFailure(
        'decrypt_failed',
        'An error field could not be decrypted.',
      );
    }
    final code = _parseCode(row.errorCode);
    return Message(
      text: text,
      role:
          row.role == MessageRole.assistant.name
              ? MessageRole.assistant
              : MessageRole.user,
      status:
          code != null || error != null
              ? MessageStatus.error
              : MessageStatus.sent,
      reasoning: reasoning,
      error: error,
      errorCode: code,
      truncated: row.truncated,
    );
  }

  db.MessagesCompanion messageCompanion({
    required String conversationId,
    required int seq,
    required Message message,
    required String messageId,
    required int createdAt,
    String? finishReason,
    int? promptTokens,
    int? completionTokens,
  }) {
    return db.MessagesCompanion.insert(
      id: messageId,
      conversationId: conversationId,
      seq: seq,
      role: message.role.name,
      textCipher: _cipher.sealString(message.text, aad: textAad(messageId)),
      reasoningCipher: Value<String?>(
        message.reasoning == null
            ? null
            : _cipher.sealString(
              message.reasoning!,
              aad: reasoningAad(messageId),
            ),
      ),
      errorCode: Value<String?>(message.errorCode?.name),
      errorMessage: Value<String?>(
        message.error == null
            ? null
            : _cipher.sealString(message.error!, aad: errorAad(messageId)),
      ),
      finishReason: Value<String?>(finishReason),
      promptTokens: Value<int?>(promptTokens),
      completionTokens: Value<int?>(completionTokens),
      truncated: Value<bool>(message.truncated),
      createdAt: createdAt,
    );
  }

  ChatErrorCode? _parseCode(String? raw) {
    if (raw == null) return null;
    for (final value in ChatErrorCode.values) {
      if (value.name == raw) return value;
    }
    return null;
  }
}

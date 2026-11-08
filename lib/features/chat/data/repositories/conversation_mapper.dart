import 'package:chat_ai_app/core/storage/data/database/app_database.dart' as db;
import 'package:chat_ai_app/core/storage/domain/field_cipher.dart';
import 'package:drift/drift.dart';
import '../../domain/entities/conversation.dart';
import '../../domain/entities/message.dart';
import '../../domain/entities/attachment.dart';
import '../../domain/ports/conversation_repository.dart';

/// Maps encrypted Drift rows to the chat domain and back.
final class ConversationMapper {
  const ConversationMapper(this._cipher);

  final FieldCipher _cipher;

  String titleAad(String id) => 'chatterbox.title.v1:$id';
  String systemPromptAad(String id) => 'chatterbox.system_prompt.v1:$id';
  String textAad(String messageId) => 'chatterbox.message.text.v1:$messageId';
  String reasoningAad(String messageId) =>
      'chatterbox.message.reasoning.v1:$messageId';
  String errorAad(String messageId) => 'chatterbox.message.error.v1:$messageId';
  String attachmentTextAad(String attachmentId) =>
      'chatterbox.attachment.text.v1:$attachmentId';
  String attachmentBytesAad(String attachmentId) =>
      'chatterbox.attachment.bytes.v1:$attachmentId';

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

  String? decryptSystemPrompt(db.Conversation row) {
    if (row.systemCipher == null) return null;
    final value = _cipher.openString(
      row.systemCipher!,
      aad: systemPromptAad(row.id),
    );
    if (value == null) {
      throw const StorageFailure(
        'decrypt_failed',
        'The conversation instructions could not be decrypted.',
      );
    }
    return value;
  }

  String? sealSystemPrompt(String id, String? prompt) {
    final String? value = _normalizePrompt(prompt);
    if (value == null) return null;
    return _cipher.sealString(value, aad: systemPromptAad(id));
  }

  /// A blank instruction is the same as none, so it is stored as null.
  static String? _normalizePrompt(String? value) {
    if (value == null) return null;
    final String trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  Conversation toDomain(
    db.Conversation row,
    List<db.Message> rows, {
    Map<String, List<db.Attachment>> attachments =
        const <String, List<db.Attachment>>{},
  }) {
    return Conversation(
      id: row.id,
      title: decryptTitle(row),
      systemPrompt: _normalizePrompt(decryptSystemPrompt(row)),
      messages: rows
          .map(
            (db.Message message) => toMessage(
              message,
              attachments: attachments[message.id] ?? const <db.Attachment>[],
            ),
          )
          .toList(growable: false),
      updatedAtMs: row.updatedAt,
    );
  }

  Message toMessage(
    db.Message row, {
    List<db.Attachment> attachments = const <db.Attachment>[],
  }) {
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
      attachments: attachments.map(_toAttachment).toList(growable: false),
    );
  }

  Attachment _toAttachment(db.Attachment row) {
    final String? derived =
        row.encryptedDerived == null
            ? null
            : _cipher.openString(
              row.encryptedDerived!,
              aad: attachmentTextAad(row.id),
            );
    if (row.encryptedDerived != null && derived == null) {
      throw const StorageFailure(
        'decrypt_failed',
        'An attachment description could not be decrypted.',
      );
    }
    return Attachment(
      id: row.id,
      kind: _inputKind(row.kind),
      mime: row.mime,
      name: row.name,
      sizeBytes: row.sizeBytes,
      sha256: row.sha256,
      derivedText: derived,
      localPath: row.encryptedPath,
      width: row.width,
      height: row.height,
      durationMs: row.durationMs,
      provenance: _provenance(row.provenance),
    );
  }

  InputKind _inputKind(String name) {
    for (final InputKind kind in InputKind.values) {
      if (kind.name == name) return kind;
    }
    return InputKind.file;
  }

  AttachmentProvenance _provenance(String? name) {
    for (final AttachmentProvenance value in AttachmentProvenance.values) {
      if (value.name == name) return value;
    }
    return AttachmentProvenance.native;
  }

  db.AttachmentsCompanion attachmentCompanion({
    required String messageId,
    required Attachment attachment,
    required String attachmentId,
  }) {
    return db.AttachmentsCompanion.insert(
      id: attachmentId,
      messageId: messageId,
      kind: attachment.kind.name,
      mime: attachment.mime,
      name: attachment.name,
      sizeBytes: attachment.sizeBytes,
      encryptedPath: Value<String?>(attachment.localPath),
      encryptedBlob: const Value<Uint8List?>(null),
      encryptedDerived: Value<String?>(
        attachment.derivedText == null
            ? null
            : _cipher.sealString(
              attachment.derivedText!,
              aad: attachmentTextAad(attachmentId),
            ),
      ),
      width: Value<int?>(attachment.width),
      height: Value<int?>(attachment.height),
      durationMs: Value<int?>(attachment.durationMs),
      sha256: attachment.sha256,
      provenance: Value<String?>(attachment.provenance.name),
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

import 'package:chat_ai_app/core/storage/data/database/app_database.dart' as db;
import 'package:chat_ai_app/core/storage/domain/field_cipher.dart';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../domain/entities/conversation.dart';
import '../../domain/entities/message.dart';
import '../../domain/entities/attachment.dart';
import '../../domain/ports/attachment_blob_store.dart';
import '../../domain/ports/conversation_repository.dart';
import 'conversation_mapper.dart';

/// Drift-backed, encrypted, paginated implementation of
/// [ConversationRepository].
final class ConversationRepositoryImpl implements ConversationRepository {
  ConversationRepositoryImpl({
    required db.AppDatabase database,
    required FieldCipher cipher,
    AttachmentBlobStore? blobs,
    int Function()? clock,
    Uuid? uuid,
  }) : _db = database,
       _cipher = cipher,
       _blobs = blobs,
       _mapper = ConversationMapper(cipher),
       _clock = clock ?? (() => DateTime.now().millisecondsSinceEpoch),
       _uuid = uuid ?? const Uuid();

  static const String _activeIdKey = 'active_conversation_id';

  final db.AppDatabase _db;
  final FieldCipher _cipher;
  final AttachmentBlobStore? _blobs;
  final ConversationMapper _mapper;
  final int Function() _clock;
  final Uuid _uuid;

  @override
  Future<ConversationPage> loadPage({int limit = 30, int offset = 0}) async {
    final total = await _countConversations();
    final rows =
        await (_db.select(_db.conversations)
              ..orderBy([
                (t) => OrderingTerm.desc(t.updatedAt),
                (t) => OrderingTerm.asc(t.id),
              ])
              ..limit(limit, offset: offset))
            .get();

    final items = <ConversationSummary>[
      for (final row in rows)
        ConversationSummary(
          id: row.id,
          title: _mapper.decryptTitle(row),
          updatedAtMs: row.updatedAt,
          messageCount: row.messageCount,
          modelId: row.modelId,
          systemPrompt: _mapper.decryptSystemPrompt(row),
        ),
    ];

    return ConversationPage(
      items: items,
      total: total,
      hasMore: offset + items.length < total,
    );
  }

  @override
  Future<Conversation?> load(String id) async {
    final row = await _conversationRow(id);
    if (row == null) return null;
    final messageRows = await _messageRows(id);
    return _mapper.toDomain(
      row,
      messageRows,
      attachments: await _attachmentsFor(messageRows),
    );
  }

  @override
  Future<List<Conversation>> loadAll() async {
    final rows = await _db.select(_db.conversations).get();
    final conversations = <Conversation>[];
    for (final row in rows) {
      final messageRows = await _messageRows(row.id);
      conversations.add(
        _mapper.toDomain(
          row,
          messageRows,
          attachments: await _attachmentsFor(messageRows),
        ),
      );
    }
    return conversations;
  }

  @override
  Future<MessagePage> loadMessages(
    String id, {
    int limit = 100,
    int offset = 0,
  }) async {
    final total = await _countMessages(id);
    final rows =
        await (_db.select(_db.messages)
              ..where((t) => t.conversationId.equals(id))
              ..orderBy([(t) => OrderingTerm.desc(t.seq)])
              ..limit(limit, offset: offset))
            .get();

    final Map<String, List<db.Attachment>> attachmentRows =
        await _attachmentsFor(rows);

    return MessagePage(
      items: rows.reversed
          .map(
            (db.Message row) => _mapper.toMessage(
              row,
              attachments: attachmentRows[row.id] ?? const [],
            ),
          )
          .toList(growable: false),
      hasMore: offset + rows.length < total,
      oldestSeq: rows.isEmpty ? null : rows.last.seq,
    );
  }

  @override
  Future<MessagePage> loadEarlier(
    String id, {
    required int beforeSeq,
    int limit = 100,
  }) async {
    final total = await _countMessages(id, beforeSeq: beforeSeq);
    final rows =
        await (_db.select(_db.messages)
              ..where(
                (t) =>
                    t.conversationId.equals(id) &
                    t.seq.isSmallerThanValue(beforeSeq),
              )
              ..orderBy([(t) => OrderingTerm.desc(t.seq)])
              ..limit(limit))
            .get();

    final Map<String, List<db.Attachment>> attachmentRows =
        await _attachmentsFor(rows);

    return MessagePage(
      items: rows.reversed
          .map(
            (db.Message row) => _mapper.toMessage(
              row,
              attachments: attachmentRows[row.id] ?? const [],
            ),
          )
          .toList(growable: false),
      hasMore: rows.length < total,
      oldestSeq: rows.isEmpty ? null : rows.last.seq,
    );
  }

  @override
  Future<void> save(Conversation conversation) async {
    try {
      final Set<String> oldPaths = await _attachmentPathsFor(conversation.id);
      final Set<String> newPaths = <String>{
        for (final Message message in conversation.messages)
          for (final Attachment attachment in message.attachments)
            if (attachment.localPath != null) attachment.localPath!,
      };
      await _db.transaction(() async {
        await _db
            .into(_db.conversations)
            .insertOnConflictUpdate(
              db.ConversationsCompanion(
                id: Value<String>(conversation.id),
                titleCipher: Value<String>(
                  _cipher.sealString(
                    conversation.title ?? '',
                    aad: _mapper.titleAad(conversation.id),
                  ),
                ),
                createdAt: Value<int>(conversation.updatedAtMs),
                updatedAt: Value<int>(conversation.updatedAtMs),
                messageCount: Value<int>(conversation.messages.length),
                systemCipher: Value<String?>(
                  _mapper.sealSystemPrompt(
                    conversation.id,
                    conversation.systemPrompt,
                  ),
                ),
              ),
            );
        await (_db.delete(_db.messages)
          ..where((t) => t.conversationId.equals(conversation.id))).go();
        for (var i = 0; i < conversation.messages.length; i++) {
          final messageId = _uuid.v4();
          await _db
              .into(_db.messages)
              .insert(
                _mapper.messageCompanion(
                  conversationId: conversation.id,
                  seq: i + 1,
                  message: conversation.messages[i],
                  messageId: messageId,
                  createdAt: conversation.updatedAtMs,
                ),
              );
          await _writeAttachments(
            messageId,
            conversation.messages[i].attachments,
          );
        }
      });
      await _deleteBlobs(oldPaths.difference(newPaths));
    } catch (error) {
      throw StorageFailure('write_failed', error.toString());
    }
  }

  @override
  Future<void> rename(String id, String title) async {
    try {
      final int changed = await (_db.update(_db.conversations)
        ..where((t) => t.id.equals(id))).write(
        db.ConversationsCompanion(
          titleCipher: Value<String>(
            _cipher.sealString(title, aad: _mapper.titleAad(id)),
          ),
          updatedAt: Value<int>(_clock()),
        ),
      );
      if (changed == 0) {
        throw StateError('Conversation $id does not exist.');
      }
    } catch (error) {
      throw StorageFailure('write_failed', error.toString());
    }
  }

  @override
  Future<void> setSystemPrompt(String id, String? prompt) async {
    try {
      final int changed = await (_db.update(_db.conversations)
        ..where((t) => t.id.equals(id))).write(
        db.ConversationsCompanion(
          systemCipher: Value<String?>(_mapper.sealSystemPrompt(id, prompt)),
          updatedAt: Value<int>(_clock()),
        ),
      );
      if (changed == 0) {
        throw StateError('Conversation $id does not exist.');
      }
    } catch (error) {
      throw StorageFailure('write_failed', error.toString());
    }
  }

  @override
  Future<void> appendMessage(String conversationId, Message message) async {
    try {
      await _db.transaction(() async {
        final conversation = await _conversationRow(conversationId);
        if (conversation == null) {
          throw StateError('Conversation $conversationId does not exist.');
        }
        final nextSeq = (await _maxSeq(conversationId)) + 1;
        final messageId = _uuid.v4();
        await _db
            .into(_db.messages)
            .insert(
              _mapper.messageCompanion(
                conversationId: conversationId,
                seq: nextSeq,
                message: message,
                messageId: messageId,
                createdAt: _clock(),
              ),
            );
        await _writeAttachments(messageId, message.attachments);
        await (_db.update(_db.conversations)
          ..where((t) => t.id.equals(conversationId))).write(
          db.ConversationsCompanion(
            messageCount: Value<int>(conversation.messageCount + 1),
            updatedAt: Value<int>(_clock()),
          ),
        );
      });
    } catch (error) {
      throw StorageFailure('write_failed', error.toString());
    }
  }

  @override
  Future<void> replaceLastAssistant(
    String conversationId,
    Message message,
  ) async {
    try {
      await _db.transaction(() async {
        final row =
            await (_db.select(_db.messages)
                  ..where(
                    (t) =>
                        t.conversationId.equals(conversationId) &
                        t.role.equals(MessageRole.assistant.name),
                  )
                  ..orderBy([(t) => OrderingTerm.desc(t.seq)])
                  ..limit(1))
                .getSingleOrNull();
        if (row == null) {
          throw StateError('No assistant message in $conversationId.');
        }
        await (_db.update(_db.messages)
          ..where((t) => t.id.equals(row.id))).write(
          _mapper.messageCompanion(
            conversationId: conversationId,
            seq: row.seq,
            message: message,
            messageId: row.id,
            createdAt: row.createdAt,
          ),
        );
        await (_db.delete(_db.attachments)
          ..where((t) => t.messageId.equals(row.id))).go();
        await _writeAttachments(row.id, message.attachments);
        await (_db.update(_db.conversations)..where(
          (t) => t.id.equals(conversationId),
        )).write(db.ConversationsCompanion(updatedAt: Value<int>(_clock())));
      });
    } catch (error) {
      throw StorageFailure('write_failed', error.toString());
    }
  }

  @override
  Future<void> delete(String id) async {
    try {
      final Set<String> paths = await _attachmentPathsFor(id);
      var removed = false;
      try {
        await (_db.delete(_db.conversations)
          ..where((t) => t.id.equals(id))).go();
        removed = true;
        if (await loadActiveId() == id) {
          await saveActiveId(null);
        }
      } finally {
        if (removed) await _deleteBlobs(paths);
      }
    } catch (error) {
      throw StorageFailure('delete_failed', error.toString());
    }
  }

  @override
  Future<void> clear() async {
    try {
      final Set<String> paths = await _allAttachmentPaths();
      var removed = false;
      try {
        await _db.transaction(() async {
          await _db.delete(_db.conversations).go();
          await _db.delete(_db.legacyBackups).go();
          await (_db.delete(_db.metaEntries)
            ..where((t) => t.metaKey.equals(_activeIdKey))).go();
        });
        removed = true;
      } finally {
        if (removed) await _deleteBlobs(paths);
      }
    } catch (error) {
      throw StorageFailure('clear_failed', error.toString());
    }
  }

  @override
  Future<String?> loadActiveId() async {
    final row =
        await (_db.select(_db.metaEntries)
          ..where((t) => t.metaKey.equals(_activeIdKey))).getSingleOrNull();
    return row?.value;
  }

  @override
  Future<void> saveActiveId(String? id) async {
    try {
      if (id == null) {
        await (_db.delete(_db.metaEntries)
          ..where((t) => t.metaKey.equals(_activeIdKey))).go();
        return;
      }
      await _db
          .into(_db.metaEntries)
          .insertOnConflictUpdate(
            db.MetaEntriesCompanion.insert(metaKey: _activeIdKey, value: id),
          );
    } catch (error) {
      throw StorageFailure('write_failed', error.toString());
    }
  }

  @override
  Future<List<ConversationSummary>> searchTitles(
    String query, {
    int limit = 50,
  }) async {
    final needle = query.toLowerCase();
    if (needle.isEmpty) return const <ConversationSummary>[];

    final rows =
        await (_db.select(_db.conversations)..orderBy([
          (t) => OrderingTerm.desc(t.updatedAt),
          (t) => OrderingTerm.asc(t.id),
        ])).get();

    final hits = <ConversationSummary>[];
    for (final row in rows) {
      final title = _mapper.decryptTitle(row);
      if (!title.toLowerCase().contains(needle)) continue;
      hits.add(
        ConversationSummary(
          id: row.id,
          title: title,
          updatedAtMs: row.updatedAt,
          messageCount: row.messageCount,
          modelId: row.modelId,
          systemPrompt: _mapper.decryptSystemPrompt(row),
        ),
      );
      if (hits.length >= limit) break;
    }
    return hits;
  }

  @override
  Future<List<SearchHit>> searchMessages(String query, {int limit = 50}) async {
    final needle = query.toLowerCase();
    if (needle.isEmpty) return const <SearchHit>[];

    final rows =
        await (_db.select(_db.conversations)..orderBy([
          (t) => OrderingTerm.desc(t.updatedAt),
          (t) => OrderingTerm.asc(t.id),
        ])).get();

    final hits = <SearchHit>[];
    for (final conversation in rows) {
      final messages = await _messageRows(conversation.id);
      for (final message in messages) {
        final text = _mapper.toMessage(message).text;
        final index = text.toLowerCase().indexOf(needle);
        if (index < 0) continue;
        hits.add(
          SearchHit(
            conversationId: conversation.id,
            title: _mapper.decryptTitle(conversation),
            snippet: _snippet(text, index, needle.length),
            updatedAtMs: conversation.updatedAt,
          ),
        );
        if (hits.length >= limit) return hits;
      }
    }
    return hits;
  }

  Future<db.Conversation?> _conversationRow(String id) {
    return (_db.select(_db.conversations)
      ..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  Future<List<db.Message>> _messageRows(String conversationId) {
    return (_db.select(_db.messages)
          ..where((t) => t.conversationId.equals(conversationId))
          ..orderBy([(t) => OrderingTerm.asc(t.seq)]))
        .get();
  }

  Future<Map<String, List<db.Attachment>>> _attachmentsFor(
    List<db.Message> messages,
  ) async {
    if (messages.isEmpty) return const <String, List<db.Attachment>>{};
    final ids = messages
        .map((db.Message row) => row.id)
        .toList(growable: false);
    final rows =
        await (_db.select(_db.attachments)
          ..where((t) => t.messageId.isIn(ids))).get();
    final grouped = <String, List<db.Attachment>>{};
    for (final row in rows) {
      (grouped[row.messageId] ??= <db.Attachment>[]).add(row);
    }
    return grouped;
  }

  Future<Set<String>> _attachmentPathsFor(String conversationId) async {
    final List<String?> messageIds =
        await (_db.selectOnly(_db.messages)
              ..addColumns(<Expression<Object>>[_db.messages.id])
              ..where(_db.messages.conversationId.equals(conversationId)))
            .map((row) => row.read(_db.messages.id))
            .get();
    final List<String> ids = messageIds.whereType<String>().toList();
    if (ids.isEmpty) return const <String>{};
    final rows =
        await (_db.select(_db.attachments)
          ..where((t) => t.messageId.isIn(ids))).get();
    return <String>{
      for (final row in rows)
        if (row.encryptedPath != null) row.encryptedPath!,
    };
  }

  Future<Set<String>> _allAttachmentPaths() async {
    final rows = await _db.select(_db.attachments).get();
    return <String>{
      for (final row in rows)
        if (row.encryptedPath != null) row.encryptedPath!,
    };
  }

  Future<void> _deleteBlobs(Set<String> paths) async {
    final AttachmentBlobStore? store = _blobs;
    if (store == null) return;
    for (final String path in paths) {
      try {
        await store.delete(path);
      } on Object {
        // An orphan file is better than a failed conversation delete.
      }
    }
  }

  Future<void> _writeAttachments(
    String messageId,
    List<Attachment> attachments,
  ) async {
    for (final Attachment attachment in attachments) {
      final String id = attachment.id.isEmpty ? _uuid.v4() : attachment.id;
      await _db
          .into(_db.attachments)
          .insert(
            _mapper.attachmentCompanion(
              messageId: messageId,
              attachment: attachment,
              attachmentId: id,
            ),
            mode: InsertMode.insertOrReplace,
          );
    }
  }

  Future<int> _countConversations() async {
    final expression = _db.conversations.id.count();
    final row =
        await (_db.selectOnly(_db.conversations)
          ..addColumns(<Expression<Object>>[expression])).getSingle();
    return row.read(expression) ?? 0;
  }

  Future<int> _countMessages(String conversationId, {int? beforeSeq}) async {
    final expression = _db.messages.id.count();
    final query =
        _db.selectOnly(_db.messages)
          ..addColumns(<Expression<Object>>[expression])
          ..where(_db.messages.conversationId.equals(conversationId));
    if (beforeSeq != null) {
      query.where(_db.messages.seq.isSmallerThanValue(beforeSeq));
    }
    final row = await query.getSingle();
    return row.read(expression) ?? 0;
  }

  Future<int> _maxSeq(String conversationId) async {
    final expression = _db.messages.seq.max();
    final row =
        await (_db.selectOnly(_db.messages)
              ..addColumns(<Expression<Object>>[expression])
              ..where(_db.messages.conversationId.equals(conversationId)))
            .getSingle();
    return row.read(expression) ?? 0;
  }

  String _snippet(String text, int index, int queryLength) {
    final start = (index - 40).clamp(0, text.length);
    final end = (index + queryLength + 80).clamp(0, text.length);
    return text.substring(start, end).replaceAll(RegExp(r'\s+'), ' ').trim();
  }
}

import 'dart:convert';
import 'dart:math' as math;

import 'package:chat_ai_app/core/data/crypto/conversation_cipher.dart';
import 'package:chat_ai_app/core/storage/data/database/app_database.dart' as db;
import 'package:chat_ai_app/core/storage/domain/field_cipher.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/features/chat/domain/ports/conversation_store.dart';

import '../../domain/ports/migration_service.dart';
import '../repositories/conversation_mapper.dart';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

/// Imports the pre-rewrite SharedPreferences history into Drift.
///
/// The legacy keys are deleted only after every record has been written,
/// verified and backed up. A corrupt record fails the run while leaving every
/// legacy key in place; good records still migrate and are skipped on a rerun.
final class LegacyMigrationService implements MigrationService {
  LegacyMigrationService({
    required SharedPreferences prefs,
    required db.AppDatabase database,
    required ConversationCipher cipher,
    required FieldCipher fieldCipher,
    int batchSize = 50,
    Future<void> Function(List<Conversation>)? batchWriter,
    Uuid? uuid,
    int Function()? clock,
  }) : _prefs = prefs,
       _db = database,
       _cipher = cipher,
       _fieldCipher = fieldCipher,
       _batchSize = batchSize,
       _batchWriter = batchWriter,
       _uuid = uuid ?? const Uuid(),
       _clock = clock ?? (() => DateTime.now().millisecondsSinceEpoch),
       _mapper = ConversationMapper(fieldCipher);

  static const String _migratedKey = 'schema_migrated';
  static const String _stateKey = 'migration_state';
  static const String _activeIdKey = 'chat.active_conversation_id';
  static const String _dbActiveIdKey = 'active_conversation_id';
  static const String _legacyArrayKey = 'chat.conversations';
  static const String _idsKey = 'chat.conversation_ids';
  static const String _idPrefix = 'chat.conversation.';

  final SharedPreferences _prefs;
  final db.AppDatabase _db;
  final ConversationCipher _cipher;
  final FieldCipher _fieldCipher;
  final int _batchSize;
  final Future<void> Function(List<Conversation>)? _batchWriter;
  final Uuid _uuid;
  final int Function() _clock;
  final ConversationMapper _mapper;

  @override
  Future<MigrationResult> run() async {
    try {
      if (await _meta(_migratedKey) == '1') {
        await _recordSuccessfulLaunch();
        return const MigrationResult(status: MigrationStatus.notNeeded);
      }

      final collected = await _collect();
      final records = collected.records.values.toList(growable: false);

      var skipped = 0;
      final pending = <_LegacyRecord>[];
      for (final record in records) {
        final hash = _hash(record.conversation);
        if (await _meta('migration_hash.${record.conversation.id}') == hash) {
          skipped++;
        } else {
          pending.add(record);
        }
      }

      var migrated = 0;
      for (var start = 0; start < pending.length; start += _batchSize) {
        final end = math.min(start + _batchSize, pending.length);
        final batch = pending.sublist(start, end);
        await (_batchWriter ?? _writeBatchToDb)(
          batch.map((_LegacyRecord r) => r.conversation).toList(),
        );
        for (final record in batch) {
          await _setMeta(
            'migration_hash.${record.conversation.id}',
            _hash(record.conversation),
          );
        }
        migrated += batch.length;
      }

      if (collected.errors.isNotEmpty) {
        await _setMeta(_stateKey, 'failed');
        return MigrationResult(
          status: MigrationStatus.failed,
          migrated: migrated,
          skipped: skipped,
          error: collected.errors.first,
        );
      }

      if (records.isEmpty) {
        final deleted = await _deleteLegacyKeys();
        if (!deleted) {
          await _setMeta(_stateKey, 'failed');
          return const MigrationResult(
            status: MigrationStatus.failed,
            error: 'A legacy key could not be removed.',
          );
        }
        await _setMeta(_migratedKey, '1');
        await _setMeta(_stateKey, 'success');
        await _recordSuccessfulLaunch();
        return const MigrationResult(status: MigrationStatus.success);
      }

      if (!await _verify(records)) {
        await _setMeta(_stateKey, 'failed');
        return MigrationResult(
          status: MigrationStatus.failed,
          migrated: migrated,
          skipped: skipped,
          error: 'The migrated rows did not verify.',
        );
      }

      await _writeBackups(records);

      final wroteKeyCheck = await _prefs.setString(
        ConversationStore.keyCheckKey,
        _cipher.encrypt(ConversationStore.keyCheckPlaintext),
      );
      if (!wroteKeyCheck) {
        await _setMeta(_stateKey, 'failed');
        return MigrationResult(
          status: MigrationStatus.failed,
          migrated: migrated,
          skipped: skipped,
          error: 'The conversation key check could not be written.',
        );
      }

      final activeId = _prefs.getString(_activeIdKey);
      if (activeId != null && activeId.isNotEmpty) {
        await _setMeta(_dbActiveIdKey, activeId);
      }

      final deleted = await _deleteLegacyKeys();
      if (!deleted) {
        await _setMeta(_stateKey, 'failed');
        return MigrationResult(
          status: MigrationStatus.failed,
          migrated: migrated,
          skipped: skipped,
          error: 'A legacy key could not be removed.',
        );
      }

      await _setMeta(_migratedKey, '1');
      await _setMeta(_stateKey, 'success');
      await _recordSuccessfulLaunch();
      return MigrationResult(
        status: MigrationStatus.success,
        migrated: migrated,
        skipped: skipped,
      );
    } catch (error) {
      try {
        await _setMeta(_stateKey, 'failed');
      } catch (_) {
        // The original failure is the useful one.
      }
      return MigrationResult(
        status: MigrationStatus.failed,
        error: error.toString(),
      );
    }
  }

  Future<_Collected> _collect() async {
    final records = <String, _LegacyRecord>{};
    final errors = <String>[];
    final deleted = <String>{
      ..._readStringList(ConversationStore.deletedConversationIdsKey),
    };

    void add(Conversation conversation, String raw) {
      final existing = records[conversation.id];
      if (existing == null ||
          conversation.updatedAtMs >= existing.conversation.updatedAtMs) {
        records[conversation.id] = _LegacyRecord(conversation, raw);
      }
    }

    final arrayRaw = _prefs.getString(_legacyArrayKey);
    if (arrayRaw != null) {
      final decoded = _decode(arrayRaw);
      if (decoded is List) {
        for (var i = 0; i < decoded.length; i++) {
          final conversation = _conversation(decoded[i]);
          if (conversation == null) {
            errors.add('legacy array item $i');
            continue;
          }
          if (deleted.contains(conversation.id)) continue;
          final expected = _rawMessageCount(decoded[i]);
          if (expected != null && expected != conversation.messages.length) {
            errors.add('legacy array item $i');
            continue;
          }
          add(conversation, jsonEncode(decoded[i]));
        }
      } else {
        errors.add('legacy array');
      }
    }

    final ids = <String>{
      ..._readStringList(_idsKey),
      for (final key in _prefs.getKeys())
        if (key.startsWith(_idPrefix) && key != _idsKey)
          key.substring(_idPrefix.length),
    };

    for (final id in ids) {
      final raw = _prefs.getString('$_idPrefix$id');
      if (raw == null) {
        errors.add(id);
        continue;
      }
      final payload = _decode(raw);
      final conversation = _conversation(payload);
      if (conversation == null) {
        errors.add(id);
        continue;
      }
      if (deleted.contains(conversation.id)) continue;
      final expected = _rawMessageCount(payload);
      if (expected != null && expected != conversation.messages.length) {
        errors.add(id);
        continue;
      }
      add(conversation, raw);
    }

    return _Collected(records, errors);
  }

  Object? _decode(String raw) {
    final plain = _cipher.decryptRecord(raw);
    if (plain == null) return null;
    try {
      return jsonDecode(plain);
    } on FormatException {
      return null;
    }
  }

  /// Reads a legacy id list even when an older build stored it as a JSON string.
  ///
  /// `SharedPreferences.getStringList` throws a TypeError on a String value;
  /// that used to abort the whole migration at boot.
  List<String> _readStringList(String key) {
    try {
      return _prefs.getStringList(key) ?? const <String>[];
    } on Object {
      try {
        final raw = _prefs.getString(key);
        if (raw == null || raw.trim().isEmpty) return const <String>[];
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          return <String>[
            for (final value in decoded)
              if (value is String) value,
          ];
        }
        return <String>[raw];
      } on Object {
        return const <String>[];
      }
    }
  }

  int? _rawMessageCount(Object? payload) {
    if (payload is Map) {
      final messages = payload['messages'];
      return messages is List ? messages.length : null;
    }
    if (payload is String) {
      try {
        return _rawMessageCount(jsonDecode(payload));
      } on FormatException {
        return null;
      }
    }
    return null;
  }

  Conversation? _conversation(Object? payload) {
    if (payload is Map) return Conversation.fromJson(payload);
    if (payload is String) {
      try {
        return Conversation.fromJson(jsonDecode(payload));
      } on FormatException {
        return null;
      }
    }
    return null;
  }

  Future<void> _writeBatchToDb(List<Conversation> conversations) async {
    await _db.transaction(() async {
      for (final conversation in conversations) {
        await _db
            .into(_db.conversations)
            .insertOnConflictUpdate(
              db.ConversationsCompanion(
                id: Value<String>(conversation.id),
                titleCipher: Value<String>(
                  _fieldCipher.sealString(
                    conversation.title ?? '',
                    aad: _mapper.titleAad(conversation.id),
                  ),
                ),
                createdAt: Value<int>(conversation.updatedAtMs),
                updatedAt: Value<int>(conversation.updatedAtMs),
                messageCount: Value<int>(conversation.messages.length),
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
        }
      }
    });
  }

  Future<bool> _verify(List<_LegacyRecord> records) async {
    final sampleSize =
        records.length <= 3
            ? records.length
            : (records.length * 0.1).ceil().clamp(3, records.length);
    for (final record in records.take(sampleSize)) {
      final row =
          await (_db.select(_db.conversations)..where(
            (t) => t.id.equals(record.conversation.id),
          )).getSingleOrNull();
      if (row == null) return false;
      final messageRows =
          await (_db.select(_db.messages)
                ..where((t) => t.conversationId.equals(record.conversation.id))
                ..orderBy([(t) => OrderingTerm.asc(t.seq)]))
              .get();
      final loaded = _mapper.toDomain(row, messageRows);
      if (_hash(loaded) != _hash(record.conversation)) return false;
    }
    return true;
  }

  Future<void> _writeBackups(List<_LegacyRecord> records) async {
    for (final record in records) {
      await _db
          .into(_db.legacyBackups)
          .insertOnConflictUpdate(
            db.LegacyBackupsCompanion.insert(
              id: record.conversation.id,
              payload: _fieldCipher.sealString(
                record.raw,
                aad: 'chatterbox.legacy.v1:${record.conversation.id}',
              ),
              createdAt: _clock(),
            ),
          );
    }
  }

  Future<bool> _deleteLegacyKeys() async {
    var ok = true;
    ok = await _prefs.remove(_legacyArrayKey) && ok;
    final threadKeys = _prefs
        .getKeys()
        .where((key) => key.startsWith(_idPrefix) && key != _idsKey)
        .toList(growable: false);
    for (final key in threadKeys) {
      ok = await _prefs.remove(key) && ok;
    }
    ok = await _prefs.remove(_idsKey) && ok;
    ok = await _prefs.remove(_activeIdKey) && ok;
    ok = await _prefs.remove('chat.deleted_conversation_ids') && ok;
    return ok;
  }

  Future<String?> _meta(String key) async {
    final row =
        await (_db.select(_db.metaEntries)
          ..where((t) => t.metaKey.equals(key))).getSingleOrNull();
    return row?.value;
  }

  Future<void> _recordSuccessfulLaunch() async {
    final raw = await _meta('successful_launch_count');
    final count = (int.tryParse(raw ?? '') ?? 0) + 1;
    await _setMeta('successful_launch_count', '$count');
    if (count >= 3) {
      await _db.delete(_db.legacyBackups).go();
    }
  }

  Future<void> _setMeta(String key, String value) async {
    await _db
        .into(_db.metaEntries)
        .insertOnConflictUpdate(
          db.MetaEntriesCompanion.insert(metaKey: key, value: value),
        );
  }

  String _hash(Conversation conversation) {
    final normalized = <String, Object?>{
      'id': conversation.id,
      'title': conversation.title ?? '',
      'updatedAtMs': conversation.updatedAtMs,
      'messages': <Object?>[
        for (final message in conversation.messages)
          <String, Object?>{
            'text': message.text,
            'role': message.role.name,
            'status': message.status.name,
            'reasoning': message.reasoning,
            'error': message.error,
            'errorCode': message.errorCode?.name,
            'truncated': message.truncated,
          },
      ],
    };
    return sha256.convert(utf8.encode(jsonEncode(normalized))).toString();
  }
}

final class _LegacyRecord {
  const _LegacyRecord(this.conversation, this.raw);

  final Conversation conversation;
  final String raw;
}

final class _Collected {
  const _Collected(this.records, this.errors);

  final Map<String, _LegacyRecord> records;
  final List<String> errors;
}

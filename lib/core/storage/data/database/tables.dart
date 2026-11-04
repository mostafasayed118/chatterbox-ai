import 'package:drift/drift.dart';

@TableIndex(name: 'idx_conversations_updated_at', columns: {#updatedAt})
class Conversations extends Table {
  TextColumn get id => text()();
  TextColumn get titleCipher => text()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  IntColumn get messageCount => integer().withDefault(const Constant(0))();
  TextColumn get modelId => text().nullable()();
  TextColumn get systemCipher => text().nullable()();
  IntColumn get schemaVersion => integer().withDefault(const Constant(1))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class Messages extends Table {
  TextColumn get id => text()();
  TextColumn get conversationId =>
      text().references(Conversations, #id, onDelete: KeyAction.cascade)();
  IntColumn get seq => integer()();
  TextColumn get role => text()();
  TextColumn get textCipher => text()();
  TextColumn get reasoningCipher => text().nullable()();
  TextColumn get errorCode => text().nullable()();
  TextColumn get errorMessage => text().nullable()();
  TextColumn get finishReason => text().nullable()();
  IntColumn get promptTokens => integer().nullable()();
  IntColumn get completionTokens => integer().nullable()();
  BoolColumn get truncated => boolean().withDefault(const Constant(false))();
  IntColumn get createdAt => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<Set<Column<Object>>> get uniqueKeys => [
    {conversationId, seq},
  ];
}

@TableIndex(name: 'idx_attachments_message', columns: {#messageId})
class Attachments extends Table {
  TextColumn get id => text()();
  TextColumn get messageId =>
      text().references(Messages, #id, onDelete: KeyAction.cascade)();
  TextColumn get kind => text()();
  TextColumn get mime => text()();
  TextColumn get name => text()();
  IntColumn get sizeBytes => integer()();
  TextColumn get encryptedPath => text().nullable()();
  BlobColumn get encryptedBlob => blob().nullable()();
  TextColumn get encryptedDerived => text().nullable()();
  IntColumn get width => integer().nullable()();
  IntColumn get height => integer().nullable()();
  IntColumn get durationMs => integer().nullable()();
  TextColumn get sha256 => text()();
  TextColumn get provenance => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class SettingsEntries extends Table {
  TextColumn get settingKey => text().named('key')();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {settingKey};
}

class MetaEntries extends Table {
  TextColumn get metaKey => text().named('key')();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {metaKey};
}

class LegacyBackups extends Table {
  TextColumn get id => text()();
  TextColumn get payload => text()();
  IntColumn get createdAt => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

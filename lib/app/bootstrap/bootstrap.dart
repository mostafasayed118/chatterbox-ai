import 'package:chat_ai_app/app/bootstrap/bootstrap_result.dart';
import 'package:chat_ai_app/app/di/core_flags.dart';
import 'package:chat_ai_app/app/di/repository_conversation_store.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/ai_providers.dart';
import 'package:chat_ai_app/core/storage/data/crypto/field_cipher_impl.dart';
import 'package:chat_ai_app/core/storage/data/database/app_database.dart' as db;
import 'package:chat_ai_app/core/storage/data/database/database_opener.dart';
import 'package:chat_ai_app/core/storage/data/repositories/settings_repository_impl.dart';
import 'package:chat_ai_app/core/storage/domain/settings_repository.dart';
import 'package:chat_ai_app/features/chat/data/files/attachment_blob_store.dart';
import 'package:chat_ai_app/features/chat/data/migration/legacy_migration_service.dart';
import 'package:chat_ai_app/features/chat/data/repositories/conversation_repository_impl.dart';
import 'package:chat_ai_app/features/chat/domain/ports/conversation_repository.dart';
import 'package:chat_ai_app/features/chat/domain/ports/migration_service.dart';
import 'package:chat_ai_app/core/data/crypto/conversation_cipher.dart';
import 'package:chat_ai_app/core/data/keys/key_preferences.dart';
import 'package:chat_ai_app/core/data/keys/legacy_key_migration.dart';
import 'package:chat_ai_app/core/data/keys/secure_key_store.dart';
import 'package:chat_ai_app/core/data/keys/web_key_store.dart';
import 'package:chat_ai_app/core/domain/ports/key_store.dart';
import 'package:chat_ai_app/core/presentation/theme/theme_notifier.dart';
import 'package:chat_ai_app/features/auth/presentation/providers/onboarding_provider.dart';
import 'package:chat_ai_app/features/chat/data/datasources/memory_conversation_store.dart';
import 'package:chat_ai_app/features/chat/data/datasources/prefs_conversation_store.dart';
import 'package:chat_ai_app/features/chat/data/mappers/conversation_hydration.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/domain/ports/conversation_store.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/initial_chat_snapshot.dart';
import 'package:chat_ai_app/features/notifications/domain/ports/reminder_store.dart';
import 'package:chat_ai_app/features/recovery/data/recovery_code_service.dart';
import 'package:chat_ai_app/features/settings/presentation/providers/locale_provider.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Builds everything the widget tree needs before the first app frame.
typedef Bootstrap = Future<BootstrapResult> Function();

/// Builds the bootstrap result for a web launch after the gate resolves it.
///
/// Injectable for tests; the default forwards the choice to [bootstrapApp].
typedef WebBootstrap =
    Future<BootstrapResult> Function({
      required Uint8List? webKey,
      required bool sessionOnly,
    });

/// Reads preferences, decodes the chat history and migrates the API key.
///
/// Every step may throw it is not safe here to let any failure reach the
/// caller: `BootLoader` turns it into a retryable error screen instead of
/// leaving the native splash on screen forever.
Future<BootstrapResult> bootstrapApp({
  Future<SharedPreferences> Function()? loadPreferences,
  KeyStore keyStore = const SecureKeyStore(),
  ConversationKeyStore? conversationKeyStore,
  bool? encryptConversations,
  bool? webMode,
  Uint8List? webKey,
  bool webSessionOnly = false,
  Future<InitialChatSnapshot> Function(ConversationHydrationPayload payload)?
  decode,
  CoreFlags flags = const CoreFlags(),
  QueryExecutor Function()? openDatabase,
}) async {
  final CoreFlags coreFlags = flags;
  final SharedPreferences preferences =
      await (loadPreferences ?? SharedPreferences.getInstance)();
  await _repairPreferences(preferences);

  // Web has no OS keychain. The caller either supplies the data key it
  // unlocked from the passphrase-wrapped envelope, or explicitly starts a
  // session-only launch that never touches chat storage. Native behavior is
  // unchanged below.
  final bool isWeb = webMode ?? kIsWeb;
  late ConversationStore chatStore;
  ConversationCipher? conversationCipher;
  late InitialChatSnapshot snapshot;
  late Map<String, MessageWindow> messageWindows;
  var conversationMigrationFailed = false;
  ConversationRepository? conversationRepository;
  SettingsRepository? settingsRepository;

  if (isWeb) {
    if (webSessionOnly) {
      // Nothing is read and nothing is written: the history is forgotten when
      // the app closes and disk data is left exactly as it was.
      chatStore = MemoryConversationStore();
      snapshot = const (conversations: <Conversation>[], activeId: null);
      messageWindows = const <String, MessageWindow>{};
    } else {
      final Uint8List? key = webKey;
      if (key == null) {
        throw const WebKeyRequiredException(
          'A web conversation key is required unless storage is session-only.',
        );
      }
      conversationCipher = ConversationCipher(key);
      try {
        _validateConversationKey(preferences, conversationCipher);
      } on ConversationKeyException {
        // A key that opens the wrapped envelope but no saved chat is stale or
        // corrupt. Return to the web gate instead of booting an empty history.
        throw const WebKeyRequiredException(
          'The saved chats are encrypted with a different key.',
        );
      }
      final hydrated = await _hydrateEncryptedStore(
        preferences,
        conversationCipher,
        decode: decode,
      );
      chatStore = hydrated.store;
      snapshot = hydrated.snapshot;
      messageWindows = const <String, MessageWindow>{};
      conversationMigrationFailed = hydrated.migrationFailed;
    }
  } else {
    // Native builds encrypt saved conversations. The key must be resolved
    // before the store exists, and a missing key with existing ciphertext is
    // fatal for this launch: generating a replacement would make that history
    // permanent garbage. BootLoader turns the typed failure into its retryable
    // screen.
    final bool encryptionEnabled = encryptConversations ?? !kIsWeb;
    db.AppDatabase? newDatabase;
    var newStorageHasRows = false;
    if (encryptionEnabled && coreFlags.useNewStorage) {
      newDatabase = db.AppDatabase((openDatabase ?? openAppDatabase)());
      newStorageHasRows = await _hasNewStorageRows(newDatabase);
    }
    if (encryptionEnabled) {
      final conversationKeys =
          conversationKeyStore ?? const SecureConversationKeyStore();
      final ConversationKey key = await conversationKeys.loadOrCreate(
        encryptedDataExists:
            _hasEncryptedRecords(preferences) || newStorageHasRows,
      );
      if (key.created) {
        // A new key means any old recovery envelope belongs to a key that no
        // longer opens current data. Keeping it would let stale code overwrite
        // the live key later. The recovery gate will offer a fresh code.
        await preferences.remove(RecoveryCodeStore.wrappedKey);
        await preferences.remove(RecoveryCodeStore.skippedKey);
      }
      conversationCipher = ConversationCipher(key.bytes);
      _validateConversationKey(preferences, conversationCipher);
      if (newStorageHasRows) {
        await _validateNewStorageKey(newDatabase!, conversationCipher);
      }
    }
    var usedNewStorage = false;
    if (coreFlags.useNewStorage && conversationCipher != null) {
      final database = newDatabase!;
      final fieldCipher = FieldCipherImpl(conversationCipher.key);
      final migration =
          await LegacyMigrationService(
            prefs: preferences,
            database: database,
            cipher: conversationCipher,
            fieldCipher: fieldCipher,
          ).run();
      if (migration.status == MigrationStatus.failed) {
        await database.close();
        throw StorageFailure(
          'migration_failed',
          migration.error ?? 'The legacy history could not be migrated.',
        );
      }
      settingsRepository = SettingsRepositoryImpl(database);
      final repository = ConversationRepositoryImpl(
        database: database,
        cipher: fieldCipher,
        blobs: createAttachmentBlobStore(fieldCipher),
      );
      // Boot carries headers only; the active thread is the one transcript
      // loaded eagerly. Opening another thread hydrates it on demand.
      final List<ConversationSummary> summaries = <ConversationSummary>[];
      var offset = 0;
      while (true) {
        final ConversationPage page = await repository.loadPage(
          limit: 500,
          offset: offset,
        );
        summaries.addAll(page.items);
        if (!page.hasMore) break;
        offset += page.items.length;
      }
      final String? savedActiveId = await repository.loadActiveId();
      final String? activeId =
          savedActiveId != null &&
                  summaries.any(
                    (ConversationSummary summary) =>
                        summary.id == savedActiveId,
                  )
              ? savedActiveId
              : (summaries.isEmpty ? null : summaries.first.id);
      final ConversationSummary? activeSummary =
          activeId == null
              ? null
              : summaries.firstWhere(
                (ConversationSummary summary) => summary.id == activeId,
              );
      final MessagePage? activePage =
          activeId == null
              ? null
              : await repository.loadMessages(activeId, limit: 100);
      final Conversation? activeConversation =
          activeSummary == null
              ? null
              : Conversation(
                id: activeSummary.id,
                title: activeSummary.title.isEmpty ? null : activeSummary.title,
                systemPrompt: activeSummary.systemPrompt,
                updatedAtMs: activeSummary.updatedAtMs,
                messages: activePage?.items ?? const <Message>[],
              );
      final List<Conversation> conversations = <Conversation>[
        for (final ConversationSummary summary in summaries)
          if (summary.id == activeId && activeConversation != null)
            activeConversation
          else
            Conversation(
              id: summary.id,
              title: summary.title.isEmpty ? null : summary.title,
              systemPrompt: summary.systemPrompt,
              updatedAtMs: summary.updatedAtMs,
              messages: const <Message>[],
            ),
      ];
      conversationRepository = repository;
      snapshot = (conversations: conversations, activeId: activeId);
      chatStore = RepositoryConversationStore(
        repository,
        initialConversations: conversations,
        initialActiveId: activeId,
      );
      messageWindows = <String, MessageWindow>{
        if (activeId != null)
          activeId: (
            oldestSeq: activePage?.oldestSeq,
            hasEarlier: activePage?.hasMore ?? false,
          ),
      };
      usedNewStorage = true;
    }

    if (!usedNewStorage) {
      if (newDatabase != null) {
        await newDatabase.close();
      }
      final hydrated = await _hydrateEncryptedStore(
        preferences,
        conversationCipher,
        decode: decode,
      );
      chatStore = hydrated.store;
      snapshot = hydrated.snapshot;
      messageWindows = const <String, MessageWindow>{};
      conversationMigrationFailed = hydrated.migrationFailed;
    }
  }

  // One-way migration: earlier builds kept the key in plaintext preferences.
  // A removed key leaves a tombstone, so the old plaintext copy is never
  // re-imported. The plaintext copy is removed only after the keychain
  // confirms the write, so a host without a working keychain cannot lose the
  // key; the failure is surfaced through [keyStorageFailedProvider].
  final LegacyKeyMigration migration = await migrateLegacyKey(
    preferences,
    keyStore,
  );

  // A failed delete can leave the credential in the OS store; the tombstone is
  // the user's decision and must win for this launch.
  KeyReadResult secure = const KeyReadResult.missing();
  bool storageFailed = migration.storageFailed;
  if (!KeyPreferences(preferences).removalTombstone) {
    secure = await keyStore.readWithStatus();
    storageFailed = storageFailed || secure.failed;
  }
  final String secureKey = secure.value?.trim() ?? '';
  final String initialApiKey =
      secureKey.isNotEmpty ? secureKey : (migration.sessionKey ?? '');

  return BootstrapResult(
    preferences: preferences,
    conversationStore: chatStore,
    conversationRepository: conversationRepository,
    settingsRepository: settingsRepository,
    initialChatSnapshot: snapshot,
    initialMessageWindows: messageWindows,
    keyStore: keyStore,
    initialApiKey: initialApiKey.trim(),
    keyStorageFailed: storageFailed,
    conversationCipher: conversationCipher,
    conversationMigrationFailed: conversationMigrationFailed,
  );
}

/// Builds the prefs store, decodes its snapshot and encrypts legacy records.
///
/// One store instance serves the whole launch. It decodes the snapshot and
/// performs every later write, so the fingerprint caches seeded here stay
/// warm; a second instance would rewrite every thread on the first save.
/// [cipher] is null only for the native plaintext path.
Future<
  ({
    PrefsConversationStore store,
    InitialChatSnapshot snapshot,
    bool migrationFailed,
  })
>
_hydrateEncryptedStore(
  SharedPreferences preferences,
  ConversationCipher? cipher, {
  Future<InitialChatSnapshot> Function(ConversationHydrationPayload)? decode,
}) async {
  final PrefsConversationStore store = PrefsConversationStore(
    preferences,
    cipher: cipher,
  );
  final ConversationHydrationPayload payload = store.readHydrationPayload();
  final InitialChatSnapshot snapshot = await (decode ??
      (payload) => _decodeInBackground(payload, cipher?.key))(payload);
  store.seedFromHydration(payload, snapshot);

  // Legacy plaintext is rewritten as envelopes before the app is usable. A
  // failure keeps every plaintext record and the legacy blob for a later boot;
  // it never blocks startup and never drops data.
  var migrationFailed = false;
  if (cipher != null) {
    migrationFailed = !await store.migrateToEncrypted();
    if (migrationFailed) {
      debugPrint(
        'Conversation encryption migration incomplete; retrying on next launch.',
      );
    }
  }
  return (store: store, snapshot: snapshot, migrationFailed: migrationFailed);
}

Future<InitialChatSnapshot> _decodeInBackground(
  ConversationHydrationPayload payload,
  Uint8List? key,
) {
  if (key == null) return compute(decodeHydrationPayload, payload);
  return compute(decodeHydrationPayloadWithKey, (payload: payload, key: key));
}

/// Whether any stored conversation data is already envelope-like.
///
/// Only the shape is inspected; boot must decide whether a key is required
/// before it can decrypt anything. Envelope-like includes damaged headers and
/// future versions: a missing key must not silently create a replacement that
/// leaves that data unreadable. The legacy blob counts too because migration
/// may encrypt it in place.
bool _hasEncryptedRecords(SharedPreferences preferences) {
  for (final key in preferences.getKeys().toList()) {
    if (!key.startsWith(ConversationStore.conversationKeyPrefix)) continue;
    final raw = preferences.getString(key);
    if (raw != null && ConversationCipher.looksLikeEnvelopeLike(raw)) {
      return true;
    }
  }
  final legacy = preferences.getString(ConversationStore.conversationsKey);
  if (legacy != null && ConversationCipher.looksLikeEnvelopeLike(legacy)) {
    return true;
  }
  final keyCheck = preferences.getString(ConversationStore.keyCheckKey);
  return keyCheck != null && ConversationCipher.looksLikeEnvelopeLike(keyCheck);
}

/// Whether the Drift store already holds at least one thread.
Future<bool> _hasNewStorageRows(db.AppDatabase database) async {
  final expression = database.conversations.id.count();
  final row =
      await (database.selectOnly(database.conversations)
        ..addColumns(<Expression<Object>>[expression])).getSingle();
  return (row.read(expression) ?? 0) > 0;
}

/// Proves [cipher] can open the first stored title and message.
///
/// Prefs-only validation cannot see the migrated rows, so this is the check
/// that stops a replacement key from being generated after the legacy keys are
/// gone.
Future<void> _validateNewStorageKey(
  db.AppDatabase database,
  ConversationCipher cipher,
) async {
  final fieldCipher = FieldCipherImpl(cipher.key);
  final conversation =
      await (database.select(database.conversations)
        ..limit(1)).getSingleOrNull();
  if (conversation == null) return;
  if (fieldCipher.openString(
        conversation.titleCipher,
        aad: 'chatterbox.title.v1:${conversation.id}',
      ) ==
      null) {
    throw const ConversationKeyException(
      'The conversation key cannot open the saved history.',
    );
  }
  final message =
      await (database.select(database.messages)..limit(1)).getSingleOrNull();
  if (message != null &&
      fieldCipher.openString(
            message.textCipher,
            aad: 'chatterbox.message.text.v1:${message.id}',
          ) ==
          null) {
    throw const ConversationKeyException(
      'The conversation key cannot open the saved history.',
    );
  }
}

/// Fails boot when exact envelopes exist but the active key opens none.
///
/// A key that cannot decrypt any current-format record is almost certainly the
/// wrong key, and continuing would show an empty history while migration keeps
/// the unreadable ciphertext. Envelope-like future-version records do not
/// prove a wrong key: this build cannot decrypt them by design.
void _validateConversationKey(
  SharedPreferences preferences,
  ConversationCipher cipher,
) {
  var exactEnvelopes = 0;
  var opened = false;
  void inspect(String? raw) {
    if (raw == null || !cipher.isEnvelope(raw)) return;
    exactEnvelopes++;
    if (cipher.decryptRecord(raw) != null) opened = true;
  }

  for (final key in preferences.getKeys().toList()) {
    if (!key.startsWith(ConversationStore.conversationKeyPrefix)) continue;
    inspect(preferences.getString(key));
  }
  inspect(preferences.getString(ConversationStore.conversationsKey));
  inspect(preferences.getString(ConversationStore.keyCheckKey));
  if (exactEnvelopes > 0 && !opened) {
    throw const ConversationKeyException(
      'The conversation key cannot open the saved history.',
    );
  }
}

/// Deletes every conversation record and the conversation key.
///
/// Only the explicit destructive recovery action on the boot error screen may
/// call this: it is the one path that intentionally discards unreadable
/// ciphertext.
Future<void> resetConversationStorageData({
  required SharedPreferences preferences,
  ConversationKeyStore? conversationKeyStore,
  QueryExecutor Function()? openDatabase,
}) async {
  if (openDatabase != null) {
    try {
      final database = db.AppDatabase(openDatabase());
      await database.delete(database.conversations).go();
      await database.delete(database.legacyBackups).go();
      await database.close();
    } on Object {
      // A host without Drift (web/tests) has no SQLite rows to clear.
    }
  }

  final keys = preferences.getKeys().toList();
  for (final key in keys) {
    final isConversation =
        key.startsWith(ConversationStore.conversationKeyPrefix) ||
        key == ConversationStore.conversationsKey ||
        key == ConversationStore.conversationIdsKey ||
        key == ConversationStore.activeIdKey ||
        key == ConversationStore.deletedConversationIdsKey ||
        key == ConversationStore.keyCheckKey ||
        key == RecoveryCodeStore.wrappedKey ||
        key == RecoveryCodeStore.skippedKey ||
        key == WebKeyStore.wrappedKey;
    if (!isConversation) continue;
    try {
      await preferences.remove(key);
    } on Object {
      // Keep deleting the rest; the retried boot reports the residue.
    }
  }
  await (conversationKeyStore ?? const SecureConversationKeyStore())
      .deleteKey();
}

/// Drops values stored under the wrong type.
///
/// `SharedPreferences.getString` throws on an int, so one corrupted value
/// would otherwise crash every provider that reads it after startup.
Future<void> _repairPreferences(SharedPreferences preferences) async {
  final List<String> corrupt = <String>[
    for (final String key in preferences.getKeys().toList())
      if (!_hasExpectedType(key, preferences.get(key))) key,
  ];
  for (final String key in corrupt) {
    await preferences.remove(key);
  }
}

bool _hasExpectedType(String key, Object? value) {
  if (value == null) return true;
  if (key == SecureKeyStore.clearedPreferencesKey ||
      key == OnboardingStatusNotifier.storageKey ||
      key == RecoveryCodeStore.skippedKey) {
    return value is bool;
  }
  if (key == SecureKeyStore.legacyPreferencesKey ||
      key == BaseUrlNotifier.storageKey ||
      key == SelectedModelNotifier.storageKey ||
      key == ThemeNotifier.storageKey ||
      key == LocaleNotifier.storageKey ||
      key == ConversationStore.conversationsKey ||
      key == ConversationStore.conversationIdsKey ||
      key == ConversationStore.activeIdKey ||
      key == ConversationStore.deletedConversationIdsKey ||
      key == ReminderStore.timeKey ||
      key == ReminderStore.languageKey ||
      key == ReminderStore.copyKey ||
      key == RecoveryCodeStore.wrappedKey ||
      key == WebKeyStore.wrappedKey ||
      key.startsWith(ConversationStore.conversationKeyPrefix)) {
    return value is String;
  }
  if (key == ReminderStore.hourKey || key == ReminderStore.minuteKey) {
    return value is int;
  }
  if (key == ReminderStore.enabledKey || key == ReminderStore.cleanupKey) {
    return value is bool;
  }
  return true;
}

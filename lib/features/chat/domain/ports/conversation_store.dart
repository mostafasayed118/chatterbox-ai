import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';

/// The preference-key prefix under which each encoded thread is stored.
const String conversationStorageKeyPrefix = 'chat.conversation.';

/// The preference key holding one encoded thread.
String conversationStorageKey(String id) => '$conversationStorageKeyPrefix$id';

/// Historical creation guidance, retained for callers that still reference it.
///
/// Threads are no longer capped: loading keeps every stored thread and
/// creating a new one is always allowed. This constant is not enforced.
const int maxHydratedConversations = 100;

/// Persists the conversation threads.
///
/// Each thread has its own key, with a small id index for the order. Saving a
/// message therefore rewrites only the touched thread instead of the whole
/// history; if transcripts grow, swap the implementation for SQLite behind this
/// interface.
abstract interface class ConversationStore {
  /// Legacy key: the entire history as one JSON array. Read once, migrated to
  /// one key per thread, then removed.
  static const String conversationsKey = 'chat.conversations';

  /// Newest-first ids of the per-thread keys that exist.
  static const String conversationIdsKey = 'chat.conversation_ids';

  static const String conversationKeyPrefix = conversationStorageKeyPrefix;

  static const String activeIdKey = 'chat.active_conversation_id';

  /// A known plaintext sealed with the conversation key after a successful
  /// SQLite migration. It keeps key-loss and recovery checks working after the
  /// per-thread prefs records are gone.
  static const String keyCheckKey = 'chat.key_check';

  /// The exact plaintext stored under [keyCheckKey].
  static const String keyCheckPlaintext = 'chatterbox.key_check.v1';

  /// Ids deleted locally whose record key could not be removed from disk.
  ///
  /// A failed removal must not resurrect a thread on the next launch, so the
  /// intent is recorded until a later removal succeeds and prunes it.
  static const String deletedConversationIdsKey =
      'chat.deleted_conversation_ids';

  static String conversationKey(String id) => conversationStorageKey(id);

  /// Every saved thread, newest first.
  List<Conversation> loadAll();

  /// Writes the history. Returns false when any durable write failed.
  Future<bool> saveAll(List<Conversation> conversations);

  String? loadActiveId();

  /// Writes the active id. Returns false when the durable write failed.
  Future<bool> saveActiveId(String? id);

  /// Removes every stored thread. Returns false when any removal failed.
  Future<bool> clear();

  /// Rewrites any remaining legacy plaintext records as encrypted envelopes.
  ///
  /// Returns true when there is nothing left to migrate.
  Future<bool> migrateToEncrypted();
}

/// A store that can write the loaded threads without replacing the rest.
///
/// The lazy chat controller keeps only summaries for unopened threads; a full
/// [ConversationStore.saveAll] would treat those omissions as deletes. This
/// side interface writes exactly the hydrated conversations and deletes only
/// ids the caller names.
abstract interface class PartialConversationStore {
  /// Writes [conversations] and leaves every omitted thread untouched.
  Future<bool> saveHydrated(List<Conversation> conversations);

  /// Deletes one persisted thread.
  Future<bool> deletePersisted(String id);
}

/// A decoded chat history, ready to seed the first state before the frame runs.
typedef HydratedConversations =
    ({List<Conversation> conversations, String? activeId});

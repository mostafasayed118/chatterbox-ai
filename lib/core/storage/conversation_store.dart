import 'dart:async';
import 'dart:convert';

import 'package:chat_ai_app/core/storage/conversation.dart';
import 'package:chat_ai_app/core/storage/conversation_hydration.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

export 'package:chat_ai_app/core/storage/conversation_hydration.dart';

/// Maximum number of threads a user may create.
///
/// This is a creation guard, never a retention rule: loading and saving keep
/// every stored thread, and creating a new one is refused at the limit instead
/// of deleting the oldest.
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

  static String conversationKey(String id) => conversationStorageKey(id);

  /// Every saved thread, newest first.
  List<Conversation> loadAll();

  Future<void> saveAll(List<Conversation> conversations);

  String? loadActiveId();

  Future<void> saveActiveId(String? id);

  Future<void> clear();
}

/// The SharedPreferences-backed implementation.
class PrefsConversationStore implements ConversationStore {
  PrefsConversationStore(this._preferences)
    : _lastSavedActiveId = _preferences.getString(
        ConversationStore.activeIdKey,
      );

  final SharedPreferences _preferences;

  /// The id this store last wrote. Rewriting an unchanged value would wake the
  /// platform channel on every save for no benefit.
  String? _lastSavedActiveId;

  /// The timestamp last read from or written to each per-thread key.
  /// [saveAll] uses it to skip [Conversation.encode] for unchanged records.
  final Map<String, int> _lastEncodedAt = <String, int>{};

  /// The id order last written to (or read from) the index.
  List<String> _lastIndex = const <String>[];

  /// The legacy-array migration while it runs. Saves and clears wait for it so
  /// a stale legacy write can never land after a newer one.
  Future<void>? _migration;

  @override
  List<Conversation> loadAll() {
    final payload = readHydrationPayload();
    final hydrated = hydrateConversations(payload);
    final conversations = hydrated.conversations;
    final ids = <String>[
      for (final conversation in conversations) conversation.id,
    ];

    if (hydrated.usedLegacy) {
      _lastEncodedAt.clear();
      _lastIndex = const <String>[];
      if (_migration == null) {
        final migration = _migrate(conversations, ids);
        _migration = migration;
        unawaited(migration);
      }
      return conversations;
    }

    _lastEncodedAt
      ..clear()
      ..addEntries(
        conversations.map(
          (conversation) => MapEntry(conversation.id, conversation.updatedAtMs),
        ),
      );

    // The per-thread index is authoritative once it exists and agrees with the
    // records: a stale legacy blob alongside it is leftover data that a later
    // clear must remove, not a second source of truth. An index that missed a
    // valid record (or listed a dead one) is repaired below instead.
    if (hydrated.hadUsableIndex &&
        !hydrated.needsRepair &&
        hydrated.staleKeys.isEmpty &&
        conversations.isNotEmpty) {
      _lastIndex = ids;
      return conversations;
    }

    // A missing, corrupt, empty or partial index must not hide records that
    // still exist under their own `chat.conversation.<id>` keys.
    _lastIndex = const <String>[];
    final bool needsPersist =
        ids.isNotEmpty ||
        hydrated.staleKeys.isNotEmpty ||
        hydrated.needsRepair ||
        payload.index != null;
    if (needsPersist && _migration == null) {
      final recovery = _recover(ids, hydrated.staleKeys);
      _migration = recovery;
      unawaited(recovery);
    }
    return conversations;
  }

  /// The raw chat keys, read synchronously without decoding any record.
  ///
  /// [decodeHydrationPayload] turns this into a [HydratedConversations] outside
  /// the UI isolate; the prefs object never leaves this method.
  ConversationHydrationPayload readHydrationPayload() {
    final records = <String, String>{};
    for (final key in _preferences.getKeys().toList()) {
      if (!key.startsWith(ConversationStore.conversationKeyPrefix)) continue;
      records[key.substring(ConversationStore.conversationKeyPrefix.length)] =
          _preferences.getString(key) ?? '';
    }
    return (
      index: _preferences.getString(ConversationStore.conversationIdsKey),
      records: records,
      legacy: _preferences.getString(ConversationStore.conversationsKey),
      activeId: _preferences.getString(ConversationStore.activeIdKey),
    );
  }

  /// Seeds the write caches from the snapshot decoded off the UI isolate.
  ///
  /// `main()` reads the raw payload, decodes it in a background isolate and
  /// hands the result back here. Without this, the production store instance
  /// would start with empty fingerprint caches and rewrite every thread on the
  /// first save. Only snapshots whose records exist under their per-thread
  /// keys are seeded; a legacy-array snapshot still has to be written out.
  void seedFromHydration(
    ConversationHydrationPayload payload,
    HydratedConversations snapshot,
  ) {
    final bool perThreadSnapshot =
        snapshot.conversations.isNotEmpty &&
        snapshot.conversations.every(
          (conversation) => payload.records.containsKey(conversation.id),
        );
    if (!perThreadSnapshot) {
      _lastEncodedAt.clear();
      _lastIndex = const <String>[];
      return;
    }
    _lastEncodedAt
      ..clear()
      ..addEntries(
        snapshot.conversations.map(
          (conversation) => MapEntry(conversation.id, conversation.updatedAtMs),
        ),
      );
    // What is actually on disk, not what the snapshot shows: an incomplete
    // index must still be rewritten on the first save.
    _lastIndex = decodeIndexIds(payload.index) ?? const <String>[];
  }

  @override
  Future<void> saveAll(List<Conversation> conversations) async {
    final migration = _migration;
    if (migration != null) await migration;

    final sorted = newestFirst(conversations);
    final ids = <String>[for (final conversation in sorted) conversation.id];

    // Only changed threads are encoded: a save that touches one message must
    // not serialize the whole history.
    var writtenAll = true;
    for (final conversation in sorted) {
      if (_lastEncodedAt[conversation.id] == conversation.updatedAtMs) continue;
      final written = await _preferences.setString(
        ConversationStore.conversationKey(conversation.id),
        conversation.encode(),
      );
      if (written) {
        _lastEncodedAt[conversation.id] = conversation.updatedAtMs;
      } else {
        writtenAll = false;
      }
    }

    // `_lastIndex` is included so a record that was indexed but could not be
    // decoded still gets its key cleaned up once it leaves the list.
    final stale = <String>{
      ..._lastEncodedAt.keys,
      ..._lastIndex,
    }.difference(<String>{...ids});
    for (final id in stale) {
      final removed = await _preferences.remove(
        ConversationStore.conversationKey(id),
      );
      if (removed) _lastEncodedAt.remove(id);
    }

    if (!listEquals(ids, _lastIndex)) {
      final written = await _preferences.setString(
        ConversationStore.conversationIdsKey,
        jsonEncode(ids),
      );
      if (written) {
        _lastIndex = ids;
      } else {
        writtenAll = false;
      }
    }

    // A session seeded from the hydration snapshot never ran the legacy
    // migration. Once every per-thread write and the index succeeded, the old
    // array is redundant; dropping it stops a later recovery from resurrecting
    // threads the snapshot already capped away.
    if (writtenAll) {
      await _preferences.remove(ConversationStore.conversationsKey);
    }
  }

  @override
  String? loadActiveId() =>
      _preferences.getString(ConversationStore.activeIdKey);

  @override
  Future<void> saveActiveId(String? id) async {
    if (id == _lastSavedActiveId) return;
    final bool written;
    if (id == null) {
      written = await _preferences.remove(ConversationStore.activeIdKey);
    } else {
      written = await _preferences.setString(ConversationStore.activeIdKey, id);
    }
    // A failed platform write must leave the cache unchanged so the next save
    // retries instead of believing the value is already persisted.
    if (written) _lastSavedActiveId = id;
  }

  @override
  Future<void> clear() async {
    final migration = _migration;
    if (migration != null) await migration;
    final keys =
        _preferences
            .getKeys()
            .where(
              (key) => key.startsWith(ConversationStore.conversationKeyPrefix),
            )
            .toList();
    for (final key in keys) {
      await _preferences.remove(key);
    }
    await _preferences.remove(ConversationStore.conversationIdsKey);
    await _preferences.remove(ConversationStore.conversationsKey);
    await _preferences.remove(ConversationStore.activeIdKey);
    _lastEncodedAt.clear();
    _lastIndex = const <String>[];
    _lastSavedActiveId = null;
  }

  Future<void> _recover(List<String> ids, List<String> staleKeys) async {
    try {
      for (final key in staleKeys) {
        final removed = await _preferences.remove(key);
        if (removed) {
          _lastEncodedAt.remove(
            key.substring(ConversationStore.conversationKeyPrefix.length),
          );
        }
      }
      final written = await _preferences.setString(
        ConversationStore.conversationIdsKey,
        jsonEncode(ids),
      );
      if (written) _lastIndex = ids;
    } catch (_) {
      // Keep the recovered view in memory; the next save rewrites the index.
    } finally {
      _migration = null;
    }
  }

  Future<void> _migrate(
    List<Conversation> conversations,
    List<String> ids,
  ) async {
    try {
      for (final conversation in conversations) {
        final written = await _preferences.setString(
          ConversationStore.conversationKey(conversation.id),
          conversation.encode(),
        );
        if (!written) return;
      }
      final indexed = await _preferences.setString(
        ConversationStore.conversationIdsKey,
        jsonEncode(ids),
      );
      if (!indexed) return;
      _lastIndex = ids;
      // Everything is under the new keys now; only here is the old copy
      // allowed to go.
      await _preferences.remove(ConversationStore.conversationsKey);
      _lastEncodedAt
        ..clear()
        ..addEntries(
          conversations.map(
            (conversation) =>
                MapEntry(conversation.id, conversation.updatedAtMs),
          ),
        );
    } catch (_) {
      // A failed migration keeps the legacy array; the next load retries.
    } finally {
      _migration = null;
    }
  }
}

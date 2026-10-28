import 'dart:async';
import 'dart:convert';

import 'package:chat_ai_app/core/storage/conversation.dart';
import 'package:chat_ai_app/core/data/crypto/conversation_cipher.dart';
import 'package:chat_ai_app/core/storage/conversation_hydration.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

export 'package:chat_ai_app/core/storage/conversation_hydration.dart';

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

/// The SharedPreferences-backed implementation.
class PrefsConversationStore implements ConversationStore {
  PrefsConversationStore(this._preferences, {this.cipher})
    : _lastSavedActiveId = _preferences.getString(
        ConversationStore.activeIdKey,
      ),
      _tombstones = <String>{
        ...?decodeIndexIds(
          _preferences.getString(ConversationStore.deletedConversationIdsKey),
        ),
      };

  final SharedPreferences _preferences;

  /// Encrypts record payloads at rest. Null keeps plaintext storage, as on
  /// the web and for tests that are not exercising encryption.
  final ConversationCipher? cipher;

  /// The id this store last wrote. Rewriting an unchanged value would wake the
  /// platform channel on every save for no benefit.
  String? _lastSavedActiveId;

  /// The timestamp last read from or written to each per-thread key.
  /// [saveAll] uses it to skip [Conversation.encode] for unchanged records.
  final Map<String, int> _lastEncodedAt = <String, int>{};

  /// The id order last written to (or read from) the index.
  List<String> _lastIndex = const <String>[];

  /// Deleted ids that must stay hidden until their record key is gone.
  final Set<String> _tombstones;

  /// Whether [_tombstones] differs from what is on disk.
  bool _tombstonesDirty = false;

  /// The legacy-array migration while it runs. Saves and clears wait for it so
  /// a stale legacy write can never land after a newer one.
  Future<void>? _migration;

  /// The in-flight encryption migration, shared by concurrent callers.
  Future<bool>? _encryptionMigration;

  @override
  List<Conversation> loadAll() {
    final payload = readHydrationPayload();
    final hydrated = hydrateConversations(payload, key: cipher?.key);
    final conversations = <Conversation>[
      for (final conversation in hydrated.conversations)
        if (!_tombstones.contains(conversation.id)) conversation,
    ];
    final ids = <String>[
      for (final conversation in conversations) conversation.id,
    ];

    if (hydrated.usedLegacy) {
      _lastEncodedAt.clear();
      _lastIndex = const <String>[];
      if (_migration == null) {
        final migration = _scheduleStorageMigration();
        _migration = migration;
        unawaited(migration);
      }
      return conversations;
    }

    _seedEncodedAt(payload, conversations);

    // The per-thread index is authoritative once it exists and agrees with the
    // records: a stale legacy blob alongside it is leftover data that a later
    // clear must remove, not a second source of truth. An index that missed a
    // valid record (or listed a dead one) is repaired below instead.
    if (hydrated.hadUsableIndex &&
        !hydrated.needsRepair &&
        hydrated.staleKeys.isEmpty &&
        conversations.isNotEmpty) {
      _lastIndex = ids;
      _scheduleTombstoneCleanup();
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
    _scheduleTombstoneCleanup();
    return conversations;
  }

  /// The raw chat keys, read synchronously without decoding any record.
  ///
  /// [decodeHydrationPayload] turns this into a [HydratedConversations] outside
  /// the UI isolate; the prefs object never leaves this method. Tombstoned
  /// records are omitted here so the isolate-decode path used by `main()` sees
  /// the same history as [loadAll].
  ConversationHydrationPayload readHydrationPayload() {
    final records = <String, String>{};
    for (final key in _preferences.getKeys().toList()) {
      if (!key.startsWith(ConversationStore.conversationKeyPrefix)) continue;
      final id = key.substring(ConversationStore.conversationKeyPrefix.length);
      if (_tombstones.contains(id)) continue;
      records[id] = _preferences.getString(key) ?? '';
    }
    return (
      index: _preferences.getString(ConversationStore.conversationIdsKey),
      records: records,
      legacy: _preferences.getString(ConversationStore.conversationsKey),
      activeId: _preferences.getString(ConversationStore.activeIdKey),
      tombstones: Set<String>.unmodifiable(_tombstones),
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
    _seedEncodedAt(payload, snapshot.conversations);
    // What is actually on disk, not what the snapshot shows: an incomplete
    // index must still be rewritten on the first save.
    _lastIndex = decodeIndexIds(payload.index) ?? const <String>[];
  }

  /// Seeds the "unchanged" fingerprints only for records already stored in the
  /// configured form and proven readable with the active key.
  ///
  /// With a cipher, a plaintext record deliberately has no fingerprint, so the
  /// next save rewrites it encrypted instead of skipping it as unchanged. An
  /// envelope the key cannot open is also left unseeded: treating its shape as
  /// "saved" would let a later migration delete the readable legacy copy.
  void _seedEncodedAt(
    ConversationHydrationPayload payload,
    Iterable<Conversation> conversations,
  ) {
    final cipher = this.cipher;
    _lastEncodedAt.clear();
    for (final conversation in conversations) {
      if (cipher != null) {
        final raw = payload.records[conversation.id];
        if (raw == null ||
            !cipher.isEnvelope(raw) ||
            cipher.decryptRecord(raw) == null) {
          continue;
        }
      }
      _lastEncodedAt[conversation.id] = conversation.updatedAtMs;
    }
  }

  @override
  Future<bool> saveAll(List<Conversation> conversations) async {
    final migration = _migration;
    if (migration != null) await migration;

    final sorted = newestFirst(conversations);
    final ids = <String>[for (final conversation in sorted) conversation.id];

    // Only changed threads are encoded: a save that touches one message must
    // not serialize the whole history.
    var writtenAll = true;
    for (final conversation in sorted) {
      if (_lastEncodedAt[conversation.id] == conversation.updatedAtMs) continue;
      final payload = _encodeForStorage(conversation.encode());
      if (payload == null) {
        // Never fall back to plaintext when a cipher is configured.
        writtenAll = false;
        continue;
      }
      final written = await _preferences.setString(
        ConversationStore.conversationKey(conversation.id),
        payload,
      );
      if (written) {
        _lastEncodedAt[conversation.id] = conversation.updatedAtMs;
      } else {
        writtenAll = false;
      }
    }

    // `_lastIndex` is included so a record that was indexed but could not be
    // decoded still gets its key cleaned up once it leaves the list. Tombstones
    // are included so a previously failed removal is retried (and pruned) on
    // every save.
    final stale = <String>{
      ..._lastEncodedAt.keys,
      ..._lastIndex,
      ..._tombstones,
    }.difference(<String>{...ids});
    for (final id in stale) {
      // Ciphertext that cannot be decrypted may be recoverable with the right
      // key. It is skipped, never deleted or replaced behind the user's back.
      if (_isUndecryptableEnvelope(id)) {
        writtenAll = false;
        continue;
      }
      bool removed;
      try {
        removed = await _preferences.remove(
          ConversationStore.conversationKey(id),
        );
      } on Object {
        // A throwing remove is the same failure as a refused one: the record
        // may still exist, so it must be tombstoned before it can resurrect.
        removed = false;
      }
      if (removed) {
        _lastEncodedAt.remove(id);
        if (!await _forgetTombstone(id)) writtenAll = false;
      } else {
        // The thread is gone from the model but still on disk. Record the
        // deletion so the next launch cannot resurrect it.
        writtenAll = false;
        if (!await _rememberTombstone(id)) writtenAll = false;
      }
    }

    if (_tombstonesDirty && !await _persistTombstones()) writtenAll = false;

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

    // The legacy blob is deliberately never removed here. saveAll cannot prove
    // that every legacy thread has a verified on-disk record (the snapshot may
    // be partial, or a wrong-key envelope may hide a thread), so only
    // migrateToEncrypted() may delete it after that proof.
    return writtenAll;
  }

  /// Rewrites every legacy plaintext record as a cipher envelope.
  ///
  /// Every raw per-thread record is scanned, not only the ones that hydrate.
  /// The legacy array is removed only after every conversation it holds has a
  /// verified on-disk record with an equal or newer timestamp. A blob that
  /// cannot be represented is encrypted in place and kept. Returns true when
  /// there is nothing left to migrate.
  @override
  Future<bool> migrateToEncrypted() async {
    if (cipher == null) return true;
    final pending = _migration;
    if (pending != null) await pending;
    final existing = _encryptionMigration;
    if (existing != null) return existing;

    final running = _runStorageMigration(encrypt: true);
    _encryptionMigration = running;
    _migration = running.then<void>((_) {});
    try {
      return await running;
    } finally {
      _encryptionMigration = null;
      _migration = null;
    }
  }

  /// Runs the plaintext-to-per-thread migration from [loadAll].
  Future<void> _scheduleStorageMigration() async {
    try {
      await _runStorageMigration(encrypt: cipher != null);
    } finally {
      _migration = null;
    }
  }

  Future<bool> _runStorageMigration({required bool encrypt}) async {
    final cipher = encrypt ? this.cipher : null;
    try {
      final payload = readHydrationPayload();
      final hydrated = hydrateConversations(payload, key: cipher?.key);
      final conversations = hydrated.conversations;
      final ids = <String>[
        for (final conversation in conversations) conversation.id,
      ];
      var complete = true;
      final protectedIds = <String>{};

      // 1. Every raw record, including orphans, corrupt payloads and records
      // whose id disagrees with the index. Plaintext is encrypted byte-for-byte
      // so even a corrupt record is preserved rather than discarded.
      for (final entry in payload.records.entries) {
        if (cipher == null) continue;
        final raw = entry.value;
        if (cipher.isEnvelope(raw)) {
          if (cipher.decryptRecord(raw) != null) continue;
          protectedIds.add(entry.key);
          complete = false;
          continue;
        }
        if (cipher.isEnvelopeLike(raw)) {
          // Damaged or future-version envelope: preserve it and never pretend
          // it is plaintext.
          protectedIds.add(entry.key);
          complete = false;
          continue;
        }
        final encrypted = _encodeForStorage(raw);
        if (encrypted == null) {
          complete = false;
          continue;
        }
        final key = ConversationStore.conversationKey(entry.key);
        final written = await _preferences.setString(key, encrypted);
        final readBack = written ? _preferences.getString(key) : null;
        if (!written ||
            readBack == null ||
            cipher.decryptRecord(readBack) != raw) {
          // A refused write never changed the value; a partial write is put
          // back so the retry sees the original bytes.
          if (!written) {
            try {
              await _preferences.setString(key, raw);
            } on Object {
              // The retry verifies every record again before removing anything.
            }
          }
          complete = false;
        }
      }

      // 2. Write the newest hydrated copy of each thread. An undecryptable
      // envelope for the same id is preserved for a future correct key.
      for (final conversation in conversations) {
        final key = ConversationStore.conversationKey(conversation.id);
        if (protectedIds.contains(conversation.id)) {
          complete = false;
          continue;
        }
        final plaintext = conversation.encode();
        final raw = _preferences.getString(key);
        if (cipher == null) {
          if (raw == plaintext) continue;
          if (!await _preferences.setString(key, plaintext)) complete = false;
          continue;
        }
        if (raw != null && cipher.isEnvelope(raw)) {
          final existing = cipher.decryptRecord(raw);
          final onDisk =
              existing == null ? null : Conversation.decode(existing);
          if (onDisk != null &&
              onDisk.id == conversation.id &&
              onDisk.updatedAtMs >= conversation.updatedAtMs) {
            continue;
          }
        }
        final encrypted = _encodeForStorage(plaintext);
        if (encrypted == null) {
          complete = false;
          continue;
        }
        final written = await _preferences.setString(key, encrypted);
        final readBack = written ? _preferences.getString(key) : null;
        if (!written ||
            readBack == null ||
            cipher.decryptRecord(readBack) != plaintext) {
          if (!written && raw != null) {
            try {
              await _preferences.setString(key, raw);
            } on Object {
              // Same contract: never leave a half-written record behind.
            }
          }
          complete = false;
        }
      }

      // 3. The index always names the hydrated set.
      final diskIndex = decodeIndexIds(payload.index) ?? const <String>[];
      var indexCurrent = listEquals(ids, diskIndex);
      if (!indexCurrent) {
        indexCurrent = await _preferences.setString(
          ConversationStore.conversationIdsKey,
          jsonEncode(ids),
        );
        if (!indexCurrent) complete = false;
      }
      if (indexCurrent) _lastIndex = ids;

      // 4. The blob may only go once every thread it holds is proven to exist
      // on disk. Otherwise keep it, encrypting it in place if it was plaintext.
      final legacyRaw = payload.legacy;
      if (legacyRaw != null && legacyRaw.isNotEmpty) {
        final legacyPlain =
            cipher == null
                ? legacyRaw
                : cipher.isEnvelopeLike(legacyRaw)
                ? cipher.decryptRecord(legacyRaw)
                : legacyRaw;
        if (legacyPlain == null) {
          complete = false;
        } else {
          final legacyConversations = Conversation.decodeAll(legacyPlain);
          final emptyBlob = legacyPlain.trim() == '[]';
          final fullyRepresented =
              emptyBlob ||
              (legacyConversations.isNotEmpty &&
                  legacyConversations.every(
                    (old) =>
                        payload.tombstones.contains(old.id) ||
                        _legacyIsRepresented(old, cipher),
                  ));
          if (complete && fullyRepresented) {
            try {
              if (!await _preferences.remove(
                ConversationStore.conversationsKey,
              )) {
                complete = false;
              }
            } on Object {
              complete = false;
            }
          } else {
            complete = false;
            if (cipher != null && !cipher.isEnvelopeLike(legacyRaw)) {
              final encrypted = _encodeForStorage(legacyRaw);
              if (encrypted == null) {
                complete = false;
              } else {
                final written = await _preferences.setString(
                  ConversationStore.conversationsKey,
                  encrypted,
                );
                final readBack =
                    written
                        ? _preferences.getString(
                          ConversationStore.conversationsKey,
                        )
                        : null;
                if (!written ||
                    readBack == null ||
                    cipher.decryptRecord(readBack) != legacyRaw) {
                  if (!written) {
                    try {
                      await _preferences.setString(
                        ConversationStore.conversationsKey,
                        legacyRaw,
                      );
                    } on Object {
                      // The plaintext copy stays in place if it was never
                      // replaced; a partial write is handled by the retry.
                    }
                  }
                  complete = false;
                }
              }
            }
          }
        }
      }

      // 5. Only fingerprints of records this key can actually open are kept.
      _lastEncodedAt.clear();
      for (final conversation in conversations) {
        final raw = _preferences.getString(
          ConversationStore.conversationKey(conversation.id),
        );
        if (raw == null) continue;
        if (cipher == null) {
          if (raw == conversation.encode()) {
            _lastEncodedAt[conversation.id] = conversation.updatedAtMs;
          }
        } else if (cipher.isEnvelope(raw) &&
            cipher.decryptRecord(raw) != null) {
          _lastEncodedAt[conversation.id] = conversation.updatedAtMs;
        }
      }
      return complete;
    } catch (_) {
      // A platform error leaves the plaintext and the blob in place.
      return false;
    }
  }

  /// Whether [old] has a verified per-thread copy at least as new as itself.
  bool _legacyIsRepresented(Conversation old, ConversationCipher? cipher) {
    final raw = _preferences.getString(
      ConversationStore.conversationKey(old.id),
    );
    if (raw == null) return false;
    final decoded =
        cipher == null
            ? raw
            : cipher.isEnvelope(raw)
            ? cipher.decryptRecord(raw)
            : null;
    if (decoded == null) return false;
    final current = Conversation.decode(decoded);
    return current != null &&
        current.id == old.id &&
        current.updatedAtMs >= old.updatedAtMs;
  }

  /// Whether the stored record is envelope-like data this key cannot open.
  ///
  /// Such a record is visible as a stale key but must survive cleanup: the
  /// user may restore the correct key, or a newer build may understand it, and
  /// deleting it would make the loss permanent.
  bool _isUndecryptableEnvelope(String id) {
    final cipher = this.cipher;
    if (cipher == null) return false;
    final raw = _preferences.getString(ConversationStore.conversationKey(id));
    return raw != null &&
        cipher.isEnvelopeLike(raw) &&
        cipher.decryptRecord(raw) == null;
  }

  /// Encodes a conversation for its key, encrypting when a cipher is set.
  ///
  /// Returns null rather than falling back to plaintext on an encryption
  /// failure: silently downgrading the file is worse than reporting the write
  /// as failed.
  String? _encodeForStorage(String encoded) {
    final cipher = this.cipher;
    if (cipher == null) return encoded;
    try {
      return cipher.encrypt(encoded);
    } catch (_) {
      return null;
    }
  }

  @override
  String? loadActiveId() =>
      _preferences.getString(ConversationStore.activeIdKey);

  @override
  Future<bool> saveActiveId(String? id) async {
    if (id == _lastSavedActiveId) return true;
    final bool written;
    if (id == null) {
      written = await _preferences.remove(ConversationStore.activeIdKey);
    } else {
      written = await _preferences.setString(ConversationStore.activeIdKey, id);
    }
    // A failed platform write must leave the cache unchanged so the next save
    // retries instead of believing the value is already persisted.
    if (written) _lastSavedActiveId = id;
    return written;
  }

  @override
  Future<bool> clear() async {
    final migration = _migration;
    if (migration != null) await migration;
    final keys =
        _preferences
            .getKeys()
            .where(
              (key) => key.startsWith(ConversationStore.conversationKeyPrefix),
            )
            .toList();
    var cleared = true;
    for (final key in keys) {
      final id = key.substring(ConversationStore.conversationKeyPrefix.length);
      if (_isUndecryptableEnvelope(id)) {
        // A wrong-key or future-version record is not proven disposable, even
        // by an explicit clear: preserve it and report the incomplete wipe.
        cleared = false;
        continue;
      }
      bool removed;
      try {
        removed = await _preferences.remove(key);
      } on Object {
        // Same contract as a refused removal: hide the record on next launch.
        removed = false;
      }
      if (removed) {
        _lastEncodedAt.remove(id);
        if (!await _forgetTombstone(id)) cleared = false;
      } else {
        // The record survived the clear; hide it on the next launch instead.
        cleared = false;
        if (!await _rememberTombstone(id)) cleared = false;
      }
    }
    if (!await _preferences.remove(ConversationStore.conversationIdsKey)) {
      cleared = false;
    }
    if (!await _preferences.remove(ConversationStore.conversationsKey)) {
      cleared = false;
    }
    final activeRemoved = await _preferences.remove(
      ConversationStore.activeIdKey,
    );
    if (activeRemoved) {
      _lastSavedActiveId = null;
    } else {
      // Keep the cached value so a retried null save is not skipped.
      cleared = false;
    }
    if (_tombstonesDirty && !await _persistTombstones()) cleared = false;
    _lastEncodedAt.clear();
    _lastIndex = const <String>[];
    return cleared;
  }

  /// Retries removing tombstoned records left behind by a failed delete.
  ///
  /// Runs off the UI thread once per load; the migration slot is reused so a
  /// concurrent save cannot race the removals.
  void _scheduleTombstoneCleanup() {
    if (_tombstones.isEmpty || _migration != null) return;
    final cleanup = _dropTombstoned();
    _migration = cleanup;
    unawaited(cleanup);
  }

  Future<void> _dropTombstoned() async {
    try {
      for (final id in _tombstones.toList()) {
        final key = ConversationStore.conversationKey(id);
        if (!_preferences.containsKey(key)) {
          await _forgetTombstone(id);
          continue;
        }
        final removed = await _preferences.remove(key);
        if (removed) {
          _lastEncodedAt.remove(id);
          await _forgetTombstone(id);
        }
      }
    } catch (_) {
      // The tombstones stay authoritative; the next save retries.
    } finally {
      _migration = null;
    }
  }

  /// Adds [id] to the durable tombstone set.
  Future<bool> _rememberTombstone(String id) {
    _tombstones.add(id);
    _tombstonesDirty = true;
    return _persistTombstones();
  }

  /// Forgets [id] after its record key is confirmed gone.
  Future<bool> _forgetTombstone(String id) {
    if (!_tombstones.remove(id)) return Future<bool>.value(true);
    _tombstonesDirty = true;
    return _persistTombstones();
  }

  Future<bool> _persistTombstones() async {
    final bool written;
    if (_tombstones.isEmpty) {
      written = await _preferences.remove(
        ConversationStore.deletedConversationIdsKey,
      );
    } else {
      written = await _preferences.setString(
        ConversationStore.deletedConversationIdsKey,
        jsonEncode(_tombstones.toList()),
      );
    }
    if (written) _tombstonesDirty = false;
    return written;
  }

  Future<void> _recover(List<String> ids, List<String> staleKeys) async {
    try {
      for (final key in staleKeys) {
        final id = key.substring(
          ConversationStore.conversationKeyPrefix.length,
        );
        // A corrupt or wrong-key envelope is preserved for a future correct
        // key; only genuinely unreadable plaintext is cleaned up.
        if (_isUndecryptableEnvelope(id)) continue;
        final removed = await _preferences.remove(key);
        if (removed) {
          _lastEncodedAt.remove(id);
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
}

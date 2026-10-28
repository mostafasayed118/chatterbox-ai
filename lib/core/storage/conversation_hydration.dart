import 'dart:convert';
import 'dart:typed_data';

import 'package:chat_ai_app/core/storage/conversation.dart';
import 'package:chat_ai_app/core/data/crypto/conversation_cipher.dart';

/// The preference-key prefix under which each encoded thread is stored.
const String conversationStorageKeyPrefix = 'chat.conversation.';

/// The preference key holding one encoded thread.
String conversationStorageKey(String id) => '$conversationStorageKeyPrefix$id';

/// The raw chat keys needed to rebuild the history off the UI isolate.
///
/// Only strings and string maps travel, never the prefs object.
typedef ConversationHydrationPayload =
    ({
      String? index,
      Map<String, String> records,
      String? legacy,
      String? activeId,
      Set<String> tombstones,
    });

/// A decoded chat history, ready to seed the first state before the frame runs.
typedef HydratedConversations =
    ({List<Conversation> conversations, String? activeId});

/// A decoded history plus the evidence the store needs to repair storage.
class HydrationResult {
  const HydrationResult({
    required this.conversations,
    required this.activeId,
    required this.usedLegacy,
    required this.hadUsableIndex,
    required this.needsRepair,
    required this.staleKeys,
  });

  final List<Conversation> conversations;
  final String? activeId;

  /// The whole-history legacy array supplied the threads.
  final bool usedLegacy;

  /// A syntactically usable id index was present.
  final bool hadUsableIndex;

  /// The persisted index disagrees with the records and must be rewritten.
  final bool needsRepair;

  /// Per-thread preference keys that no longer decode to their own id.
  final List<String> staleKeys;
}

/// Decodes [payload] without touching persistent storage.
///
/// Mirrors the prefs store's load path: a complete id index is authoritative
/// for ordering, per-thread keys the index missed are still loaded (and the
/// index is marked for repair), and the legacy array is the fallback when
/// neither yields data. Corrupt records and records whose id disagrees with
/// their key are skipped; the result is newest-first and carries a valid active
/// id.
HydratedConversations decodeHydrationPayload(
  ConversationHydrationPayload payload, {
  Uint8List? key,
}) {
  final hydrated = hydrateConversations(payload, key: key);
  return (conversations: hydrated.conversations, activeId: hydrated.activeId);
}

/// The message [compute] carries when the history must be decrypted too.
///
/// Raw key bytes travel instead of a [ConversationCipher] because isolates
/// cannot share the object, and [decodeHydrationPayload] itself must keep its
/// single-argument shape for the plaintext path.
typedef ConversationDecodeRequest =
    ({ConversationHydrationPayload payload, Uint8List? key});

/// Decode entry point for `compute` when a conversation key is present.
HydratedConversations decodeHydrationPayloadWithKey(
  ConversationDecodeRequest request,
) => decodeHydrationPayload(request.payload, key: request.key);

/// The full decode result, including what the prefs store must persist.
HydrationResult hydrateConversations(
  ConversationHydrationPayload payload, {
  Uint8List? key,
}) {
  final ConversationCipher? cipher =
      key == null ? null : ConversationCipher(key);
  // A corrupt or wrong-key envelope returns null and becomes a stale key; the
  // store preserves that ciphertext instead of deleting it. Envelope-like data
  // is never passed through as legacy plaintext, even on the plaintext path.
  // Non-envelope data is plaintext.
  String? decodeRecord(String raw) {
    if (cipher != null) return cipher.decryptRecord(raw);
    return ConversationCipher.looksLikeEnvelopeLike(raw) ? null : raw;
  }

  // The blob itself may be encrypted (an incomplete migration encrypts it in
  // place). Undecryptable envelope-like blobs yield null and are preserved by
  // the store, never decoded as plaintext.
  final legacy = _decodeLegacyBlob(payload.legacy, cipher);
  final hasLegacy = legacy != null && legacy.isNotEmpty;

  final indexIds = decodeIndexIds(payload.index);
  var conversations = <Conversation>[];
  var usedLegacy = false;
  var needsRepair = false;
  final staleKeys = <String>[];

  if (indexIds != null) {
    final indexed = _decodeIndexedRecords(
      payload.records,
      indexIds,
      decodeRecord,
    );
    conversations = indexed.conversations;
    staleKeys.addAll(indexed.staleKeys);
    needsRepair = indexed.needsRepair;

    // The index can be present but incomplete (a save was interrupted after
    // writing a record but before the index). A record that exists under its
    // own key must still be visible; the next save re-indexes it.
    final indexedIds = indexIds.toSet();
    for (final entry in payload.records.entries) {
      if (indexedIds.contains(entry.key)) continue;
      needsRepair = true;
      final decoded = decodeRecord(entry.value);
      final conversation =
          decoded == null ? null : Conversation.decode(decoded);
      if (conversation == null || conversation.id != entry.key) {
        staleKeys.add(conversationStorageKey(entry.key));
        continue;
      }
      conversations.add(conversation);
    }

    if (hasLegacy) {
      final legacyConversations = Conversation.decodeAll(legacy);
      if (conversations.isEmpty) {
        conversations = legacyConversations;
        usedLegacy = true;
        // The per-thread keys were not usable; the legacy blob is the source
        // of truth and the migration will rewrite the records.
        staleKeys.clear();
        needsRepair = false;
      } else {
        // The index may be authoritative, but the blob can still hold a thread
        // the index dropped or a newer copy. Merge by id so saveAll (which no
        // longer deletes the blob) cannot strand data that only lives there.
        final merged = <String, Conversation>{
          for (final conversation in conversations)
            conversation.id: conversation,
        };
        var mergedLegacy = false;
        for (final old in legacyConversations) {
          final current = merged[old.id];
          if (current == null || old.updatedAtMs > current.updatedAtMs) {
            merged[old.id] = old;
            mergedLegacy = true;
          }
        }
        if (mergedLegacy) {
          conversations = merged.values.toList();
          usedLegacy = true;
          needsRepair = true;
        }
      }
    }
  } else if (hasLegacy) {
    // No usable index, but per-thread records may be newer than the legacy
    // blob (a crash between the first post-upgrade record write and the index
    // write). Merge by id, keeping the newest copy, and let the migration write
    // the merged set once.
    final recovered = _recoverRecords(payload.records, decodeRecord);
    final merged = <String, Conversation>{
      for (final conversation in Conversation.decodeAll(legacy))
        conversation.id: conversation,
    };
    for (final conversation in recovered.conversations) {
      final existing = merged[conversation.id];
      if (existing == null ||
          conversation.updatedAtMs >= existing.updatedAtMs) {
        merged[conversation.id] = conversation;
      }
    }
    conversations = merged.values.toList();
    staleKeys.addAll(recovered.staleKeys);
    usedLegacy = true;
    needsRepair = true;
  } else {
    final records = _recoverRecords(payload.records, decodeRecord);
    conversations = records.conversations;
    staleKeys.addAll(records.staleKeys);
    needsRepair = true;
  }

  final sorted = newestFirst(<Conversation>[
    for (final conversation in conversations)
      if (!payload.tombstones.contains(conversation.id)) conversation,
  ]);
  return HydrationResult(
    conversations: sorted,
    activeId: _resolveActiveId(payload.activeId, sorted),
    usedLegacy: usedLegacy,
    hadUsableIndex: indexIds != null,
    needsRepair: needsRepair,
    staleKeys: staleKeys,
  );
}

/// Returns [conversations] ordered newest first.
List<Conversation> newestFirst(List<Conversation> conversations) {
  final sorted = <Conversation>[...conversations];
  sorted.sort((a, b) => b.updatedAtMs.compareTo(a.updatedAtMs));
  return sorted;
}

({List<Conversation> conversations, List<String> staleKeys, bool needsRepair})
_decodeIndexedRecords(
  Map<String, String> records,
  List<String> ids,
  String? Function(String) decodeRecord,
) {
  final conversations = <Conversation>[];
  final staleKeys = <String>[];
  var needsRepair = false;
  final seen = <String>{};
  for (final id in ids) {
    if (!seen.add(id)) {
      // A duplicated index entry collapses to one id on the next write.
      needsRepair = true;
      continue;
    }
    final raw = records[id];
    if (raw == null) {
      // The index names a record that no longer exists.
      needsRepair = true;
      continue;
    }
    final decoded = decodeRecord(raw);
    final conversation = decoded == null ? null : Conversation.decode(decoded);
    if (conversation == null || conversation.id != id) {
      // A payload that does not name its own key is not trustworthy.
      staleKeys.add(conversationStorageKey(id));
      needsRepair = true;
      continue;
    }
    conversations.add(conversation);
  }
  return (
    conversations: conversations,
    staleKeys: staleKeys,
    needsRepair: needsRepair,
  );
}

({List<Conversation> conversations, List<String> staleKeys}) _recoverRecords(
  Map<String, String> records,
  String? Function(String) decodeRecord,
) {
  final conversations = <Conversation>[];
  final staleKeys = <String>[];
  for (final entry in records.entries) {
    final decoded = decodeRecord(entry.value);
    final conversation = decoded == null ? null : Conversation.decode(decoded);
    if (conversation == null || conversation.id != entry.key) {
      staleKeys.add(conversationStorageKey(entry.key));
      continue;
    }
    conversations.add(conversation);
  }
  return (conversations: conversations, staleKeys: staleKeys);
}

/// Returns the plaintext legacy array, decrypting an encrypted blob first.
///
/// Envelope-like blobs that cannot be decrypted return null: they are kept on
/// disk by the store, but they are not a readable source of conversations.
String? _decodeLegacyBlob(String? legacy, ConversationCipher? cipher) {
  if (legacy == null || legacy.isEmpty) return null;
  if (cipher == null) {
    return ConversationCipher.looksLikeEnvelopeLike(legacy) ? null : legacy;
  }
  if (!cipher.isEnvelopeLike(legacy)) return legacy;
  return cipher.decryptRecord(legacy);
}

/// Decodes the id index, keeping only non-empty string ids.
///
/// A malformed index returns null, which sends the loader down the recovery
/// path; it must never be treated as an authoritative empty index.
List<String>? decodeIndexIds(String? raw) {
  if (raw == null) return null;
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! List) return null;
    return <String>[
      for (final id in decoded)
        if (id is String && id.isNotEmpty) id,
    ];
  } catch (_) {
    return null;
  }
}

String? _resolveActiveId(String? activeId, List<Conversation> conversations) {
  if (conversations.isEmpty) return null;
  if (activeId != null && conversations.any((c) => c.id == activeId)) {
    return activeId;
  }
  return conversations.first.id;
}

import 'dart:convert';

import 'package:chat_ai_app/core/storage/conversation.dart';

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
  ConversationHydrationPayload payload,
) {
  final hydrated = hydrateConversations(payload);
  return (conversations: hydrated.conversations, activeId: hydrated.activeId);
}

/// The full decode result, including what the prefs store must persist.
HydrationResult hydrateConversations(ConversationHydrationPayload payload) {
  final indexIds = decodeIndexIds(payload.index);
  final hasLegacy = payload.legacy != null && payload.legacy!.isNotEmpty;
  var conversations = <Conversation>[];
  var usedLegacy = false;
  var needsRepair = false;
  final staleKeys = <String>[];

  if (indexIds != null) {
    final indexed = _decodeIndexedRecords(payload.records, indexIds);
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
      final conversation = Conversation.decode(entry.value);
      if (conversation == null || conversation.id != entry.key) {
        staleKeys.add(conversationStorageKey(entry.key));
        continue;
      }
      conversations.add(conversation);
    }

    if (conversations.isEmpty && hasLegacy) {
      conversations = Conversation.decodeAll(payload.legacy!);
      usedLegacy = true;
      // The per-thread keys were not usable; the legacy blob is the source of
      // truth and the migration will rewrite the records.
      staleKeys.clear();
      needsRepair = false;
    }
  } else if (hasLegacy) {
    // No usable index, but per-thread records may be newer than the legacy
    // blob (a crash between the first post-upgrade record write and the index
    // write). Merge by id, keeping the newest copy, and let the migration write
    // the merged set once.
    final recovered = _recoverRecords(payload.records);
    final merged = <String, Conversation>{
      for (final conversation in Conversation.decodeAll(payload.legacy!))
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
    final records = _recoverRecords(payload.records);
    conversations = records.conversations;
    staleKeys.addAll(records.staleKeys);
    needsRepair = true;
  }

  final sorted = newestFirst(conversations);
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
_decodeIndexedRecords(Map<String, String> records, List<String> ids) {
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
    final conversation = Conversation.decode(raw);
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
) {
  final conversations = <Conversation>[];
  final staleKeys = <String>[];
  for (final entry in records.entries) {
    final conversation = Conversation.decode(entry.value);
    if (conversation == null || conversation.id != entry.key) {
      staleKeys.add(conversationStorageKey(entry.key));
      continue;
    }
    conversations.add(conversation);
  }
  return (conversations: conversations, staleKeys: staleKeys);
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

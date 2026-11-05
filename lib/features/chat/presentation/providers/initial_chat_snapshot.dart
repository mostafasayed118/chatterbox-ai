import 'package:chat_ai_app/features/chat/domain/ports/conversation_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Chat history decoded off the UI isolate before `runApp`.
typedef InitialChatSnapshot = HydratedConversations;

/// One loaded message window: the oldest sequence and whether older turns
/// remain on disk.
typedef MessageWindow = ({int? oldestSeq, bool hasEarlier});

/// Message windows already loaded at boot (currently only the active thread).
///
/// Defaults to empty, so prefs/web and tests keep the full transcript.
final initialMessageWindowsProvider = Provider<Map<String, MessageWindow>>(
  (ref) => const <String, MessageWindow>{},
);

/// The preloaded history, or null when the store must be read synchronously.
///
/// `main()` overrides this with the decoded snapshot; tests leave it null and
/// keep the synchronous path.
final initialChatSnapshotProvider = Provider<InitialChatSnapshot?>(
  (ref) => null,
);

/// Ids whose transcripts are already in the boot snapshot.
///
/// Defaults to every snapshot thread, so prefs/web and tests keep the full
/// behavior. Boot on the Drift path overrides it with just the active thread;
/// the rest are summary placeholders until opened.
final initialHydratedConversationIdsProvider = Provider<Set<String>>((ref) {
  final snapshot = ref.watch(initialChatSnapshotProvider);
  if (snapshot == null) return const <String>{};
  return <String>{
    for (final conversation in snapshot.conversations) conversation.id,
  };
});

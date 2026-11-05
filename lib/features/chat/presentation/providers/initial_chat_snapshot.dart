import 'package:chat_ai_app/features/chat/domain/ports/conversation_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Chat history decoded off the UI isolate before `runApp`.
typedef InitialChatSnapshot = HydratedConversations;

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

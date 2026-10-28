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

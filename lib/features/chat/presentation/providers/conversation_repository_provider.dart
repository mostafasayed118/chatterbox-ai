import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/ports/conversation_repository.dart';

/// The rewritten storage port. Boot installs the Drift adapter behind
/// `CoreFlags.useNewStorage`; the pre-rewrite `conversationStoreProvider`
/// remains for the flag-off path.
final Provider<ConversationRepository>
conversationRepositoryProvider = Provider<ConversationRepository>(
  (ref) =>
      throw UnimplementedError(
        'conversationRepositoryProvider must be overridden in ProviderScope',
      ),
);

/// The repository when boot installed Drift, or null on the prefs path.
///
/// The Chats screen falls back to the in-memory chat state so web and flag-off
/// builds keep today's behavior; the paginated path activates only where the
/// repository exists.
final Provider<ConversationRepository?> conversationRepositoryOrNullProvider =
    Provider<ConversationRepository?>((ref) {
      try {
        return ref.read(conversationRepositoryProvider);
      } on UnimplementedError {
        return null;
      }
    });

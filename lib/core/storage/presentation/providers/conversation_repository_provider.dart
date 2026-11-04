import 'package:chat_ai_app/core/storage/domain/conversation_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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

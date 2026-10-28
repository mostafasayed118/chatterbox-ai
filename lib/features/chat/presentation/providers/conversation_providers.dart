import 'package:chat_ai_app/features/chat/domain/ports/conversation_store.dart';
import 'package:chat_ai_app/features/chat/domain/services/conversation_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Persists the chat threads.
///
/// `main()` overrides this with the single [PrefsConversationStore] whose
/// write caches were seeded from the hydration snapshot, so the first save
/// after launch does not rewrite every thread. There is no plaintext fallback
/// on any platform: encrypting storage is boot's responsibility, and silently
/// constructing an unencrypted store here would bypass it.
final conversationStoreProvider = Provider<ConversationStore>((ref) {
  throw UnimplementedError(
    'conversationStoreProvider must be overridden by boot so saved '
    'conversations use the resolved encryption key.',
  );
});

/// One service per provider scope: the coalesced write and the monotonic clock
/// must survive a notifier rebuild.
final conversationServiceProvider = Provider<ConversationService>(
  (ref) => ConversationService(ref.watch(conversationStoreProvider)),
);

/// Whether boot could not finish encrypting the legacy history.
///
/// Boot overrides this with [BootstrapResult.conversationMigrationFailed]; the
/// mutable notifier below lets the chat migration tile clear it after a
/// successful retry.
final initialConversationMigrationFailedProvider = Provider<bool>(
  (ref) => false,
);

/// True while some saved chats are still waiting to be encrypted.
class ConversationMigrationStatusNotifier extends Notifier<bool> {
  @override
  bool build() => ref.read(initialConversationMigrationFailedProvider);

  /// Records the outcome of a retry without touching encryption internals.
  void report(bool failed) => state = failed;
}

final conversationMigrationFailedProvider =
    NotifierProvider<ConversationMigrationStatusNotifier, bool>(
      ConversationMigrationStatusNotifier.new,
    );

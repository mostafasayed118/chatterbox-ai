import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/crypto/conversation_cipher.dart';
import 'conversation_store.dart';

/// Overridden in `main()` with the instance created before the app starts.
///
/// Keeping it synchronous means every consumer can read preferences without
/// an async gap, and tests can inject an in-memory implementation.
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) =>
      throw UnimplementedError(
        'sharedPreferencesProvider must be overridden in ProviderScope',
      ),
);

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

/// The cipher active for this launch, or null for a session-only launch or a
/// test boot with encryption disabled.
///
/// Boot overrides this with the cipher it created. Widgets must never read the
/// key bytes through it; recovery setup goes through
/// `recoveryCodeServiceProvider`, which owns key access.
final conversationCipherProvider = Provider<ConversationCipher?>((ref) => null);

/// Whether boot could not finish encrypting the legacy history.
///
/// Boot overrides this with [BootstrapResult.conversationMigrationFailed]; the
/// mutable notifier below lets Settings clear it after a successful retry.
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

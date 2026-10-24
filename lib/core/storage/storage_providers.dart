import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
/// after launch does not rewrite every thread. Falling back here still works
/// for tests and for any caller without a warmed store.
final conversationStoreProvider = Provider<ConversationStore>(
  (ref) => PrefsConversationStore(ref.watch(sharedPreferencesProvider)),
);

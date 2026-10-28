import 'package:chat_ai_app/core/domain/ports/api_key_preferences.dart';
import 'package:chat_ai_app/core/domain/ports/key_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Checked preference operations for the API-key lifecycle.
///
/// Overridden by boot with the adapter bound to the app's preference store. A
/// missing override fails loudly instead of silently losing key state.
final keyPreferencesProvider = Provider<ApiKeyPreferences>(
  (ref) =>
      throw UnimplementedError(
        'keyPreferencesProvider must be overridden in ProviderScope',
      ),
);

/// The key store the app uses.
///
/// Overridden in `main()` with a [SecureKeyStore]. Tests must override it with
/// a [MemoryKeyStore] (or a fake) so no platform channel is touched and a
/// missing override fails loudly instead of silently losing persistence.
final keyStoreProvider = Provider<KeyStore>(
  (ref) =>
      throw UnimplementedError(
        'keyStoreProvider must be overridden in ProviderScope',
      ),
);

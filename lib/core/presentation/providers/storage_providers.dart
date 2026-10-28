import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

/// Whether saved conversations are encrypted in this launch.
///
/// Boot overrides it with `conversationCipher != null`; the recovery gate and
/// tile use it to stay out of the way without reading the cipher from `app/`.
final conversationsEncryptedProvider = Provider<bool>((ref) => false);

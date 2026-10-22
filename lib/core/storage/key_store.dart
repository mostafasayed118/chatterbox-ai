import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Storage for the API key.
///
/// Kept behind an interface so tests can inject an in-memory implementation
/// and so the platform channel is never touched in a widget test.
abstract class KeyStore {
  Future<String?> read();
  Future<void> write(String value);
  Future<void> delete();
}

/// Platform keychain / Keystore backed store.
///
/// Every call is defensive: on a platform without a keychain implementation
/// (some desktop targets, or a widget test with no plugins registered) the
/// call degrades to a no-op instead of throwing.
class SecureKeyStore implements KeyStore {
  const SecureKeyStore([this._storage = const FlutterSecureStorage()]);

  final FlutterSecureStorage _storage;

  static const String storageKey = 'ai.api_key';

  /// Legacy key used by the plaintext SharedPreferences implementation.
  static const String legacyPreferencesKey = 'ai.api_key';

  @override
  Future<String?> read() async {
    try {
      return await _storage.read(key: storageKey);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String value) async {
    try {
      await _storage.write(key: storageKey, value: value);
    } catch (_) {
      // No keychain available; the in-memory notifier state still works for
      // this session.
    }
  }

  @override
  Future<void> delete() async {
    try {
      await _storage.delete(key: storageKey);
    } catch (_) {
      // Nothing to delete.
    }
  }
}

/// In-memory store, used by tests.
class MemoryKeyStore implements KeyStore {
  MemoryKeyStore([this._value]);

  String? _value;

  String? get value => _value;

  @override
  Future<String?> read() async => _value;

  @override
  Future<void> write(String value) async => _value = value;

  @override
  Future<void> delete() async => _value = null;
}

/// The key store the app uses. Overridden in `main()` with a
/// [SecureKeyStore]; defaults to an in-memory store so a test that forgets to
/// override it still runs instead of touching a platform channel.
final keyStoreProvider = Provider<KeyStore>((ref) => MemoryKeyStore());

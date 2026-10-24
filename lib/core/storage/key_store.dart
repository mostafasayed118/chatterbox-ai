import 'package:chat_ai_app/core/utils/debug_log.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show MissingPluginException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Storage for the API key.
///
/// Kept behind an interface so tests can inject an in-memory implementation
/// and so the platform channel is never touched in a widget test.
abstract class KeyStore {
  Future<String?> read();

  /// Writes [value]; returns `false` when the platform store rejected it so
  /// the caller can keep a fallback copy instead of silently losing the key.
  Future<bool> write(String value);

  /// Removes the stored key; returns `false` when the platform store could not
  /// confirm the deletion, so a caller can tell a real wipe from a failed one.
  Future<bool> delete();
}

/// Platform keychain / Keystore backed store.
///
/// Every call is defensive: on a platform without a keychain implementation
/// (some desktop targets, or a widget test with no plugins registered) a read
/// returns null and a write reports failure instead of throwing.
///
/// On the web there is no OS-protected key store, and anything written to
/// browser storage can be read by injected script (XSS). The web build is
/// therefore memory-only: the key lives in this process for the current
/// session and is never written to localStorage or any other persistent store.
class SecureKeyStore implements KeyStore {
  const SecureKeyStore([this._storage = const FlutterSecureStorage()]);

  final FlutterSecureStorage _storage;

  static const String storageKey = 'ai.api_key';

  /// Legacy key used by the plaintext SharedPreferences implementation.
  static const String legacyPreferencesKey = 'ai.api_key';

  /// Set when the user removed the key, so a stale plaintext legacy copy is
  /// never imported again on the next launch. Saving a new key clears it.
  static const String clearedPreferencesKey = 'ai.api_key_cleared';

  /// Session-only value used by the web build.
  static String? _webValue;

  @override
  Future<String?> read() async {
    if (kIsWeb) return _webValue;
    try {
      return await _storage.read(key: storageKey);
    } catch (error, stackTrace) {
      // A platform without a keychain is expected; a real read failure is not.
      if (error is! MissingPluginException) {
        debugLog('Secure key read failed', error, stackTrace);
      }
      return null;
    }
  }

  @override
  Future<bool> write(String value) async {
    if (kIsWeb) {
      _webValue = value;
      return true;
    }
    try {
      await _storage.write(key: storageKey, value: value);
      return true;
    } catch (error, stackTrace) {
      // No keychain available; the caller keeps the key in memory and keeps
      // any plaintext fallback so a later launch can retry. Only a plugin
      // failure on an unsupported platform is expected.
      if (error is! MissingPluginException) {
        debugLog('Secure key write failed', error, stackTrace);
      }
      return false;
    }
  }

  @override
  Future<bool> delete() async {
    if (kIsWeb) {
      _webValue = null;
      return true;
    }
    try {
      await _storage.delete(key: storageKey);
      return true;
    } catch (error, stackTrace) {
      // No keychain available; report the failed deletion so the UI can tell
      // the user the credential may still be on the device.
      if (error is! MissingPluginException) {
        debugLog('Secure key delete failed', error, stackTrace);
      }
      return false;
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
  Future<bool> write(String value) async {
    _value = value;
    return true;
  }

  @override
  Future<bool> delete() async {
    _value = null;
    return true;
  }
}

/// Outcome of [migrateLegacyKey].
class LegacyKeyMigration {
  const LegacyKeyMigration({this.sessionKey, this.storageFailed = false});

  /// The trimmed legacy key to use for the current session, when one existed.
  final String? sessionKey;

  /// True when the key could not be confirmed in secure storage, so the
  /// plaintext preference was kept.
  final bool storageFailed;
}

/// Moves the plaintext legacy key into [store].
///
/// A removed key leaves a tombstone ([SecureKeyStore.clearedPreferencesKey]);
/// when it is set the plaintext copy is deleted and never re-imported. A key
/// that is already in secure storage always wins over the old plaintext value,
/// so a migration can never resurrect or overwrite a newer key.
///
/// Otherwise the plaintext copy is removed only after [store] confirms the
/// write and reads the exact value back. On failure it is kept so a later
/// launch can retry; the caller keeps using [LegacyKeyMigration.sessionKey] for
/// the current session instead of dropping the credential.
Future<LegacyKeyMigration> migrateLegacyKey(
  SharedPreferences preferences,
  KeyStore store,
) async {
  final String? legacyKey = preferences.getString(
    SecureKeyStore.legacyPreferencesKey,
  );
  final bool cleared =
      preferences.getBool(SecureKeyStore.clearedPreferencesKey) ?? false;
  if (cleared) {
    if (legacyKey != null) {
      await preferences.remove(SecureKeyStore.legacyPreferencesKey);
    }
    return const LegacyKeyMigration();
  }
  if (legacyKey == null || legacyKey.trim().isEmpty) {
    return const LegacyKeyMigration();
  }
  final String trimmed = legacyKey.trim();

  // Secure storage is authoritative. An existing key was saved later than the
  // plaintext copy (or the copy would already be gone); overwriting it would
  // silently roll the credential back.
  final String? existing = await store.read();
  if (existing != null && existing.trim().isNotEmpty) {
    await preferences.remove(SecureKeyStore.legacyPreferencesKey);
    return LegacyKeyMigration(sessionKey: existing.trim());
  }

  final bool written = await store.write(trimmed);
  final String? stored = written ? await store.read() : null;
  if (written && stored == trimmed) {
    await preferences.remove(SecureKeyStore.legacyPreferencesKey);
    return LegacyKeyMigration(sessionKey: trimmed);
  }
  return LegacyKeyMigration(sessionKey: trimmed, storageFailed: true);
}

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

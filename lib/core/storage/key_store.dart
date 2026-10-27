import 'package:chat_ai_app/core/storage/storage_providers.dart';
import 'package:chat_ai_app/core/utils/debug_log.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show MissingPluginException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Result of reading the API key.
///
/// A null value from a broken keychain used to be indistinguishable from a
/// first launch. Callers that write (the legacy migration) must know the
/// difference so they never overwrite a key they simply could not read.
class KeyReadResult {
  const KeyReadResult._({this.value, this.failed = false});

  /// The stored value, or null when the key is absent.
  const KeyReadResult.present(String value) : this._(value: value);

  /// No key is stored.
  const KeyReadResult.missing() : this._();

  /// The store could not answer; the value is unknown, not empty.
  const KeyReadResult.failed() : this._(failed: true);

  final String? value;

  /// True when the read itself failed rather than returning no value.
  final bool failed;
}

/// Storage for the API key.
///
/// Kept behind an interface so tests can inject an in-memory implementation
/// and so the platform channel is never touched in a widget test.
abstract class KeyStore {
  /// Whether values written here live only for the current process.
  ///
  /// The UI must not promise a restart-safe save for a session-only store.
  bool get isSessionOnly => false;

  Future<String?> read();

  /// Reads the key while preserving the difference between "missing" and
  /// "the store failed".
  Future<KeyReadResult> readWithStatus() async {
    try {
      final String? value = await read();
      return value == null
          ? const KeyReadResult.missing()
          : KeyReadResult.present(value);
    } catch (error, stackTrace) {
      debugLog('Secure key read failed', error, stackTrace);
      return const KeyReadResult.failed();
    }
  }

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
  bool get isSessionOnly => kIsWeb;

  @override
  Future<String?> read() async => (await readWithStatus()).value;

  @override
  Future<KeyReadResult> readWithStatus() async {
    if (kIsWeb) {
      final String? value = _webValue;
      return value == null
          ? const KeyReadResult.missing()
          : KeyReadResult.present(value);
    }
    try {
      final String? value = await _storage.read(key: storageKey);
      return value == null
          ? const KeyReadResult.missing()
          : KeyReadResult.present(value);
    } catch (error, stackTrace) {
      // A platform without a keychain is expected; a real read failure is not.
      if (error is! MissingPluginException) {
        debugLog('Secure key read failed', error, stackTrace);
      }
      return const KeyReadResult.failed();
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
class MemoryKeyStore extends KeyStore {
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

/// Checked preference operations for the API-key lifecycle.
///
/// [SharedPreferences] keeps its in-memory cache up to date even when the
/// platform write fails, so the returned bool is the only failure signal. Each
/// write here is confirmed by reading the value back before reporting success.
class KeyPreferences {
  const KeyPreferences(this._preferences);

  final SharedPreferences _preferences;

  /// The plaintext legacy copy, or null when absent or the wrong type.
  String? get legacyKey {
    final Object? value = _preferences.get(SecureKeyStore.legacyPreferencesKey);
    return value is String ? value : null;
  }

  /// Whether the user's removal decision is recorded.
  bool get removalTombstone {
    final Object? value = _preferences.get(
      SecureKeyStore.clearedPreferencesKey,
    );
    return value is bool && value;
  }

  /// Records that the user removed the key.
  Future<bool> writeRemovalTombstone() async {
    final bool accepted = await _preferences.setBool(
      SecureKeyStore.clearedPreferencesKey,
      true,
    );
    return accepted && removalTombstone;
  }

  /// Clears the removal tombstone after a verified secure save.
  ///
  /// A failed `remove` is retried as an explicit `false`, which boot treats
  /// the same way, so one unsupported operation cannot make the next launch
  /// ignore a key that was just saved.
  Future<bool> clearRemovalTombstone() async {
    final bool removed = await _preferences.remove(
      SecureKeyStore.clearedPreferencesKey,
    );
    if (removed && !removalTombstone) return true;
    final bool written = await _preferences.setBool(
      SecureKeyStore.clearedPreferencesKey,
      false,
    );
    return written && !removalTombstone;
  }

  /// Removes the plaintext legacy copy.
  Future<bool> removeLegacyKey() async {
    final bool removed = await _preferences.remove(
      SecureKeyStore.legacyPreferencesKey,
    );
    return removed && legacyKey == null;
  }
}

/// Checked preference operations bound to the app's preference store.
final keyPreferencesProvider = Provider<KeyPreferences>(
  (ref) => KeyPreferences(ref.watch(sharedPreferencesProvider)),
);

/// Outcome of [migrateLegacyKey].
class LegacyKeyMigration {
  const LegacyKeyMigration({this.sessionKey, this.storageFailed = false});

  /// The trimmed legacy key to use for the current session, when one existed.
  final String? sessionKey;

  /// True when a storage step could not be confirmed, so the plaintext
  /// preference was kept (or a cleanup failed) and the next launch must retry.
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
  final KeyPreferences keyPreferences = KeyPreferences(preferences);
  final String? legacyKey = keyPreferences.legacyKey;
  if (keyPreferences.removalTombstone) {
    final bool removed =
        legacyKey == null || await keyPreferences.removeLegacyKey();
    return LegacyKeyMigration(storageFailed: !removed);
  }
  if (legacyKey == null || legacyKey.trim().isEmpty) {
    return const LegacyKeyMigration();
  }
  final String trimmed = legacyKey.trim();

  // Secure storage is authoritative. An existing key was saved later than the
  // plaintext copy (or the copy would already be gone); overwriting it would
  // silently roll the credential back. A failed read is NOT an empty store:
  // the newer key must stay untouched until the keychain can be read again.
  final KeyReadResult existing = await store.readWithStatus();
  if (existing.failed) {
    return LegacyKeyMigration(sessionKey: trimmed, storageFailed: true);
  }
  if (existing.value != null && existing.value!.trim().isNotEmpty) {
    final bool cleaned = await keyPreferences.removeLegacyKey();
    return LegacyKeyMigration(
      sessionKey: existing.value!.trim(),
      storageFailed: !cleaned,
    );
  }

  final bool written = await store.write(trimmed);
  final KeyReadResult stored =
      written ? await store.readWithStatus() : const KeyReadResult.missing();
  if (!written || stored.failed || stored.value != trimmed) {
    return LegacyKeyMigration(sessionKey: trimmed, storageFailed: true);
  }
  final bool cleaned = await keyPreferences.removeLegacyKey();
  return LegacyKeyMigration(sessionKey: trimmed, storageFailed: !cleaned);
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

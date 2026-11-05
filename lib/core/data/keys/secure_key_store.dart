import 'package:chat_ai_app/core/domain/ports/key_store.dart';
import 'package:chat_ai_app/core/utils/debug_log.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show MissingPluginException;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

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
  const SecureKeyStore({
    FlutterSecureStorage storage = const FlutterSecureStorage(),
    this.storageKey = defaultStorageKey,
  }) : _storage = storage;

  final FlutterSecureStorage _storage;

  /// The keychain entry this store reads and writes.
  ///
  /// A second instance with a different [storageKey] holds the optional Brave
  /// Search key without touching the model key.
  final String storageKey;

  static const String defaultStorageKey = 'ai.api_key';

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

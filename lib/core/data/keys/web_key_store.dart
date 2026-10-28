import 'dart:math';
import 'dart:typed_data';

import 'package:chat_ai_app/core/data/crypto/conversation_cipher.dart';
import 'package:chat_ai_app/features/chat/domain/ports/conversation_store.dart';
import 'package:chat_ai_app/core/data/crypto/secret_wrap.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A web launch had neither an unlocked key nor an explicit session-only mode.
///
/// Boot cannot invent a key for stored ciphertext, and it must not silently
/// fall back to plaintext. The caller resolves this by unlocking with the
/// passphrase or starting a session-only chat.
class WebKeyRequiredException implements Exception {
  const WebKeyRequiredException(this.message);

  final String message;

  @override
  String toString() => 'WebKeyRequiredException: $message';
}

/// Persists the passphrase-wrapped conversation key on the web.
///
/// Only the [KeyWrap] envelope is stored; the data key and the passphrase are
/// never written. The key must be unlocked once per launch and handed to boot,
/// or the launch uses session-only memory storage instead.
class WebKeyStore {
  WebKeyStore(this._preferences, {KeyWrap? keyWrap, Random? random})
    : keyWrap = keyWrap ?? KeyWrap(),
      _random = random ?? Random.secure();

  /// The preference key holding the wrapped data key.
  static const String wrappedKey = 'chat.web_encryption_wrapped';

  /// AES-256 data key length in bytes.
  static const int keyLength = ConversationCipher.keyLength;

  final SharedPreferences _preferences;
  final KeyWrap keyWrap;
  final Random _random;

  /// Whether a wrapped key exists. This does not prove the user remembers the
  /// passphrase; only [unlock] can.
  bool get isConfigured => (_wrapped ?? '').isNotEmpty;

  String? get _wrapped {
    final value = _preferences.get(wrappedKey);
    return value is String ? value : null;
  }

  /// Whether any conversation record (or the legacy blob) is already an
  /// encryption envelope. A missing key with this true must never generate a
  /// replacement that strands the saved history.
  static bool hasEncryptedRecords(SharedPreferences preferences) {
    for (final String name in preferences.getKeys().toList()) {
      if (!name.startsWith(ConversationStore.conversationKeyPrefix) &&
          name != ConversationStore.conversationsKey) {
        continue;
      }
      final value = preferences.get(name);
      if (value is String && ConversationCipher.looksLikeEnvelopeLike(value)) {
        return true;
      }
    }
    return false;
  }

  /// Recovers the data key, or null for a wrong or short passphrase, a missing
  /// configuration or a damaged envelope.
  Future<Uint8List?> unlock(String passphrase) async {
    if (!KeyWrap.isValidPassphrase(passphrase)) return null;
    final String? wrapped = _wrapped;
    if (wrapped == null || wrapped.isEmpty) return null;
    return keyWrap.unwrapSecretAsync(wrapped, passphrase);
  }

  /// Creates a random data key wrapped under [passphrase].
  ///
  /// Never overwrites an existing envelope: if another tab configured this
  /// browser first, the passphrase is used to open that envelope instead. A
  /// different passphrase returns a conflict so the UI can offer unlock/reset
  /// rather than stranding the other tab's history.
  Future<WebKeySetupResult> setupResult(String passphrase) async {
    if (!KeyWrap.isValidPassphrase(passphrase)) {
      return const WebKeySetupResult.failure();
    }
    final String? existing = _wrapped;
    if (existing != null && existing.isNotEmpty) {
      final Uint8List? opened = await keyWrap.unwrapSecretAsync(
        existing,
        passphrase,
      );
      return WebKeySetupResult(key: opened, conflict: opened == null);
    }
    final Uint8List key = Uint8List(keyLength);
    for (var i = 0; i < key.length; i++) {
      key[i] = _random.nextInt(256);
    }
    try {
      final String wrapped = await keyWrap.wrapSecretAsync(key, passphrase);
      if (!await _saveVerified(wrapped)) {
        return const WebKeySetupResult.failure();
      }
      final String? after = _wrapped;
      if (after == wrapped) return WebKeySetupResult(key: key);
      if (after != null) {
        final Uint8List? opened = await keyWrap.unwrapSecretAsync(
          after,
          passphrase,
        );
        return WebKeySetupResult(key: opened, conflict: opened == null);
      }
      return const WebKeySetupResult.failure();
    } on Object {
      // Never surface key or passphrase material; the caller only retries.
      return const WebKeySetupResult.failure();
    }
  }

  /// Compatibility wrapper returning only a key.
  Future<Uint8List?> setup(String passphrase) async =>
      (await setupResult(passphrase)).key;

  /// Re-wraps [key] under [passphrase], replacing the previous envelope.
  ///
  /// Returns false for a short passphrase, a wrong-length key or an
  /// unverifiable write. A failed rewrap leaves the old envelope in place.
  Future<bool> rewrap(String passphrase, Uint8List key) async {
    if (!KeyWrap.isValidPassphrase(passphrase)) return false;
    if (key.length != keyLength) return false;
    try {
      return await _saveVerified(
        await keyWrap.wrapSecretAsync(key, passphrase),
      );
    } on Object {
      return false;
    }
  }

  /// Removes the wrapped key, making the data key unrecoverable.
  Future<bool> clear() => _preferences.remove(wrappedKey);

  Future<bool> _saveVerified(String wrapped) async {
    final bool saved = await _preferences.setString(wrappedKey, wrapped);
    return saved && _wrapped == wrapped;
  }
}

/// Outcome of a first-time web setup attempt.
class WebKeySetupResult {
  const WebKeySetupResult({required this.key, this.conflict = false});

  const WebKeySetupResult.failure() : key = null, conflict = false;

  final Uint8List? key;

  /// True when an existing envelope belongs to a different passphrase.
  final bool conflict;
}

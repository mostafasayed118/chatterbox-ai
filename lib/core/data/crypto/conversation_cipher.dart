import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:chat_ai_app/core/data/crypto/conversation_key_lock.dart';
import 'package:chat_ai_app/core/utils/debug_log.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:pointycastle/export.dart';

/// Authenticated encryption for saved conversations.
///
/// Native builds store one AES-256-GCM envelope per thread. The envelope is
/// intentionally self-describing so a record written by a build that did not
/// encrypt (legacy plaintext) can still be read, and so a reader can tell a
/// corrupt envelope from a non-envelope payload without guessing.
///
/// Decryption is synchronous: the store hydrates history during startup and
/// cannot introduce an async gap in that path.
class ConversationCipher {
  ConversationCipher(Uint8List key) : key = Uint8List.fromList(key) {
    if (this.key.length != keyLength) {
      throw ArgumentError.value(
        this.key.length,
        'key',
        'AES-256-GCM requires a $keyLength-byte key',
      );
    }
  }

  /// AES-256 key length, in bytes.
  static const int keyLength = 32;

  /// GCM nonce length, in bytes.
  static const int nonceLength = 12;

  /// GCM authentication tag length, in bytes (128 bits).
  static const int tagLength = 16;

  static const int _macSizeBits = tagLength * 8;

  /// Associated data bound to every envelope. Changing this invalidates every
  /// existing ciphertext, so it is versioned with the payload format.
  static const String associatedData = 'chatterbox.conversation.v2';

  /// The envelope discriminator stored in the `alg` field.
  static const String algorithm = 'A256GCM';

  /// The envelope format version stored in the `v` field.
  static const int version = 2;

  static final Uint8List _aadBytes = Uint8List.fromList(
    utf8.encode(associatedData),
  );
  static final Random _random = Random.secure();

  /// The 32-byte AES key. Never log this value.
  final Uint8List key;

  /// Encrypts [plaintext] into a fresh envelope.
  ///
  /// Every call uses a new random nonce; reusing a nonce with the same key
  /// would break GCM's confidentiality guarantee.
  String encrypt(String plaintext) {
    final nonce = _randomBytes(nonceLength);
    final cipher = GCMBlockCipher(AESEngine())..init(
      true,
      AEADParameters(KeyParameter(key), _macSizeBits, nonce, _aadBytes),
    );
    final ciphertext = cipher.process(
      Uint8List.fromList(utf8.encode(plaintext)),
    );
    return jsonEncode(<String, Object>{
      'v': version,
      'alg': algorithm,
      'n': base64Encode(nonce),
      'c': base64Encode(ciphertext),
    });
  }

  /// Decrypts [raw] when it is an envelope.
  ///
  /// A value that is not envelope-like at all is legacy plaintext and is
  /// returned unchanged. Envelope-like data that is damaged, written by a
  /// future version or encrypted with another key returns null, so it is never
  /// mistaken for plaintext and deleted.
  String? decryptRecord(String raw) {
    if (!isEnvelope(raw)) return isEnvelopeLike(raw) ? null : raw;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final nonce = base64Decode(decoded['n']! as String);
      final ciphertext = base64Decode(decoded['c']! as String);
      if (nonce.length != nonceLength || ciphertext.length < tagLength) {
        return null;
      }
      final cipher = GCMBlockCipher(AESEngine())..init(
        false,
        AEADParameters(KeyParameter(key), _macSizeBits, nonce, _aadBytes),
      );
      return utf8.decode(cipher.process(ciphertext));
    } catch (_) {
      return null;
    }
  }

  /// Whether [raw] is shaped like an envelope written by this class.
  ///
  /// This is a structural check, not a decryption: boot uses it to decide
  /// whether ciphertext already exists before touching the key store.
  bool isEnvelope(String raw) => looksLikeEnvelope(raw);

  /// Static form of [isEnvelope] for callers that do not have a key yet.
  static bool looksLikeEnvelope(String raw) {
    if (!raw.startsWith('{')) return false;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map &&
          decoded['v'] == version &&
          decoded['alg'] == algorithm &&
          decoded['n'] is String &&
          decoded['c'] is String;
    } catch (_) {
      return false;
    }
  }

  /// Whether [raw] is structurally envelope-like, including damaged headers
  /// and versions written by a future build.
  ///
  /// Data matching this shape must never be interpreted as legacy plaintext:
  /// doing so would expose a corrupt record as a conversation and could let a
  /// caller delete ciphertext another key or build owns.
  bool isEnvelopeLike(String raw) => looksLikeEnvelopeLike(raw);

  /// Static form of [isEnvelopeLike] for callers that do not have a key yet.
  static bool looksLikeEnvelopeLike(String raw) {
    if (!raw.startsWith('{')) return false;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map &&
          (decoded.containsKey('v') ||
              decoded.containsKey('alg') ||
              decoded.containsKey('n') ||
              decoded.containsKey('c'));
    } catch (_) {
      return false;
    }
  }

  static Uint8List _randomBytes(int length) {
    return Uint8List.fromList(<int>[
      for (var i = 0; i < length; i++) _random.nextInt(256),
    ]);
  }
}

/// A conversation encryption key plus how it came to exist.
class ConversationKey {
  ConversationKey({required Uint8List bytes, required this.created})
    : bytes = Uint8List.fromList(bytes);

  /// The 32 raw AES-256 bytes. Never log this value.
  final Uint8List bytes;

  /// True when this launch generated the key because none existed.
  final bool created;
}

/// A key could not be read, created or validated.
///
/// Boot treats this as retryable: the secure store may be temporarily locked,
/// and generating a replacement while ciphertext exists would make the saved
/// history permanently unreadable.
class ConversationKeyException implements Exception {
  const ConversationKeyException(this.message, {this.cause});

  final String message;
  final Object? cause;

  @override
  String toString() => 'ConversationKeyException: $message';
}

/// Supplies the key used to encrypt saved conversations.
abstract interface class ConversationKeyStore {
  /// Reads the existing key, or creates and persists one when safe.
  ///
  /// When [encryptedDataExists] is true a missing key is a hard failure: the
  /// caller must not generate a replacement that cannot decrypt old records.
  Future<ConversationKey> loadOrCreate({required bool encryptedDataExists});

  /// Persists a key recovered from its one-time recovery code.
  ///
  /// The write is read back before it is trusted. Callers must only use this
  /// with a key the user proved they hold; it replaces any existing value.
  Future<void> restoreKey(Uint8List key);

  /// Removes the key. Only the explicit destructive recovery flow calls this.
  Future<void> deleteKey();
}

/// The minimal secure-storage surface the key store needs.
abstract interface class SecureValueStore {
  Future<String?> read(String key);

  Future<void> write(String key, String value);

  Future<void> delete(String key);
}

/// The production [SecureValueStore], backed by [FlutterSecureStorage].
class FlutterSecureValueStore implements SecureValueStore {
  const FlutterSecureValueStore([this._storage = const FlutterSecureStorage()]);

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// Platform keychain / Keystore backed conversation key storage.
///
/// The key is random once and then only read. It is written and read back
/// before being trusted, so a platform that silently drops the write cannot
/// produce a key that exists for only one launch. A cross-process lock keeps
/// two concurrent first launches from generating two different keys.
class SecureConversationKeyStore implements ConversationKeyStore {
  const SecureConversationKeyStore([
    this._storage = const FlutterSecureValueStore(),
    this._lock,
  ]);

  final SecureValueStore _storage;
  final ConversationKeyLock? _lock;

  static const String storageKey = 'chat.encryption_key';

  @override
  Future<ConversationKey> loadOrCreate({
    required bool encryptedDataExists,
  }) async {
    if (kIsWeb) {
      throw const ConversationKeyException(
        'Conversation encryption is disabled on the web.',
      );
    }
    try {
      return await (_lock ?? createConversationKeyLock()).run(
        () => _loadOrCreateLocked(encryptedDataExists),
      );
    } on ConversationKeyException {
      rethrow;
    } on TimeoutException catch (error) {
      debugLog('Conversation key lock timed out', error);
      throw ConversationKeyException(
        'Timed out waiting for the conversation key lock.',
        cause: error,
      );
    } catch (error, stackTrace) {
      // Never include key material in the log or the message.
      debugLog('Conversation key store failed', error, stackTrace);
      throw ConversationKeyException(
        'Secure storage is unavailable.',
        cause: error,
      );
    }
  }

  Future<ConversationKey> _loadOrCreateLocked(bool encryptedDataExists) async {
    final String? stored = await _storage.read(storageKey);
    if (stored != null) {
      try {
        return ConversationKey(bytes: _decodeStoredKey(stored), created: false);
      } on ConversationKeyException {
        if (encryptedDataExists) rethrow;
        // No ciphertext depends on this value, so replacing it loses nothing.
        await _storage.delete(storageKey);
      }
    }
    if (encryptedDataExists) {
      throw const ConversationKeyException(
        'Encrypted conversations exist, but the encryption key is missing.',
      );
    }

    final Uint8List bytes = _randomKeyBytes();
    final String encoded = base64Encode(bytes);
    await _storage.write(storageKey, encoded);
    final String? readBack = await _storage.read(storageKey);
    if (readBack != encoded) {
      throw const ConversationKeyException(
        'The encryption key could not be saved to secure storage.',
      );
    }
    return ConversationKey(bytes: bytes, created: true);
  }

  @override
  Future<void> restoreKey(Uint8List key) async {
    if (key.length != ConversationCipher.keyLength) {
      throw ArgumentError.value(
        key.length,
        'key',
        'A conversation key must be ${ConversationCipher.keyLength} bytes',
      );
    }
    if (kIsWeb) {
      throw const ConversationKeyException(
        'Conversation encryption is disabled on the web.',
      );
    }
    try {
      await (_lock ?? createConversationKeyLock()).run(
        () => _restoreKeyLocked(key),
      );
    } on ConversationKeyException {
      rethrow;
    } on TimeoutException catch (error) {
      debugLog('Conversation key lock timed out', error);
      throw ConversationKeyException(
        'Timed out waiting for the conversation key lock.',
        cause: error,
      );
    } catch (error, stackTrace) {
      // Never include key material in the log or the message.
      debugLog('Conversation key restore failed', error, stackTrace);
      throw ConversationKeyException(
        'Secure storage is unavailable.',
        cause: error,
      );
    }
  }

  Future<void> _restoreKeyLocked(Uint8List key) async {
    final String encoded = base64Encode(key);
    await _storage.write(storageKey, encoded);
    final String? readBack = await _storage.read(storageKey);
    if (readBack != encoded) {
      throw const ConversationKeyException(
        'The recovered key could not be saved to secure storage.',
      );
    }
  }

  @override
  Future<void> deleteKey() async {
    if (kIsWeb) return;
    try {
      await _storage.delete(storageKey);
    } catch (error, stackTrace) {
      debugLog('Conversation key delete failed', error, stackTrace);
      throw ConversationKeyException(
        'The conversation key could not be removed.',
        cause: error,
      );
    }
  }

  Uint8List _decodeStoredKey(String stored) {
    try {
      final bytes = base64Decode(stored);
      if (bytes.length != ConversationCipher.keyLength) {
        throw const FormatException('wrong key length');
      }
      return Uint8List.fromList(bytes);
    } catch (error) {
      throw ConversationKeyException(
        'The stored conversation key is invalid; refusing to overwrite it.',
        cause: error,
      );
    }
  }
}

/// In-memory key store for tests and for hosts without secure storage.
///
/// [failLoads] and [failWrites] let a test exercise a transient platform
/// failure without touching the real keychain.
class MemoryConversationKeyStore implements ConversationKeyStore {
  MemoryConversationKeyStore([Uint8List? initial])
    : _stored = initial == null ? null : Uint8List.fromList(initial) {
    if (initial != null && initial.length != ConversationCipher.keyLength) {
      throw ArgumentError.value(
        initial.length,
        'initial',
        'A conversation key must be ${ConversationCipher.keyLength} bytes',
      );
    }
  }

  Uint8List? _stored;

  /// Number of key reads to fail before answering.
  int failLoads = 0;

  /// Number of key creations to fail before writing.
  int failWrites = 0;

  /// How many times the key store was consulted.
  int loadCalls = 0;

  Uint8List? get storedKey =>
      _stored == null ? null : Uint8List.fromList(_stored!);

  @override
  Future<ConversationKey> loadOrCreate({
    required bool encryptedDataExists,
  }) async {
    loadCalls++;
    if (failLoads > 0) {
      failLoads--;
      throw const ConversationKeyException('Simulated key read failure.');
    }
    final existing = _stored;
    if (existing != null) {
      return ConversationKey(bytes: existing, created: false);
    }
    if (encryptedDataExists) {
      throw const ConversationKeyException(
        'Encrypted conversations exist, but the encryption key is missing.',
      );
    }
    if (failWrites > 0) {
      failWrites--;
      throw const ConversationKeyException('Simulated key write failure.');
    }
    final bytes = _randomKeyBytes();
    _stored = bytes;
    return ConversationKey(bytes: bytes, created: true);
  }

  @override
  Future<void> restoreKey(Uint8List key) async {
    if (key.length != ConversationCipher.keyLength) {
      throw ArgumentError.value(
        key.length,
        'key',
        'A conversation key must be ${ConversationCipher.keyLength} bytes',
      );
    }
    if (failWrites > 0) {
      failWrites--;
      throw const ConversationKeyException('Simulated key write failure.');
    }
    _stored = Uint8List.fromList(key);
  }

  @override
  Future<void> deleteKey() async {
    _stored = null;
  }
}

Uint8List _randomKeyBytes() {
  final random = Random.secure();
  return Uint8List.fromList(<int>[
    for (var i = 0; i < ConversationCipher.keyLength; i++) random.nextInt(256),
  ]);
}

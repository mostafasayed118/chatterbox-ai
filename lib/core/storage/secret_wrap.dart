import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

/// Crockford base32 alphabet. I, L, O and U are intentionally absent; the
/// first three are accepted as input aliases by [normalizeRecoveryCode].
const String _crockfordAlphabet = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

const int _recoveryCodeBytes = 32;
const int _recoveryCodeLength = 52;
const int _groupSize = 4;

/// Creates a fresh 32-byte recovery code in display form.
///
/// The code carries 256 bits of entropy and is grouped for transcription:
/// `XXXX-XXXX-...` (13 groups). It is only ever shown to the user; it is never
/// persisted by the app.
String generateRecoveryCode({Random? random}) {
  final Random rng = random ?? Random.secure();
  final Uint8List bytes = Uint8List(_recoveryCodeBytes);
  for (var i = 0; i < bytes.length; i++) {
    bytes[i] = rng.nextInt(256);
  }
  final String canonical = _encodeCrockford(bytes);
  final StringBuffer out = StringBuffer();
  for (var i = 0; i < canonical.length; i += _groupSize) {
    if (i > 0) out.write('-');
    final int end = min(i + _groupSize, canonical.length);
    out.write(canonical.substring(i, end));
  }
  return out.toString();
}

/// Canonicalizes a typed recovery code, or returns null when it cannot be one.
///
/// Accepts lowercase, spaces and hyphens, and the Crockford reading aliases
/// `O -> 0`, `I -> 1`, `L -> 1`. The returned value is ungrouped and uppercase
/// so the same key derivation is used for every spelling of the same code.
String? normalizeRecoveryCode(String input) {
  final String cleaned = input.toUpperCase().replaceAll(RegExp(r'[\s-]'), '');
  final StringBuffer mapped = StringBuffer();
  for (final String character in cleaned.split('')) {
    if (character == 'O') {
      mapped.write('0');
    } else if (character == 'I' || character == 'L') {
      mapped.write('1');
    } else {
      mapped.write(character);
    }
  }
  final String canonical = mapped.toString();
  if (canonical.length != _recoveryCodeLength) return null;
  for (final String character in canonical.split('')) {
    if (!_crockfordAlphabet.contains(character)) return null;
  }
  return canonical;
}

String _encodeCrockford(Uint8List bytes) {
  final StringBuffer out = StringBuffer();
  var buffer = 0;
  var bits = 0;
  for (final int byte in bytes) {
    buffer = (buffer << 8) | byte;
    bits += 8;
    while (bits >= 5) {
      bits -= 5;
      out.write(_crockfordAlphabet[(buffer >> bits) & 0x1f]);
    }
  }
  if (bits > 0) {
    out.write(_crockfordAlphabet[(buffer << (5 - bits)) & 0x1f]);
  }
  return out.toString();
}

/// Wraps the conversation key under a user-held recovery code or passphrase.
///
/// The secret is stretched with PBKDF2-HMAC-SHA256 and the resulting 256-bit
/// key encrypts the conversation key with AES-256-GCM. The envelope carries
/// only the parameters needed to repeat the derivation; it contains no key
/// material in plaintext. Wrong secrets, tampering and malformed input all
/// return null from [unwrap] / [unwrapSecret] without exposing either secret.
class KeyWrap {
  KeyWrap({this.iterations = defaultIterations, Random? random})
    : _random = random ?? Random.secure() {
    if (iterations < 1) {
      throw ArgumentError.value(iterations, 'iterations');
    }
  }

  static const int defaultIterations = 210000;
  static const int version = 1;
  static const String kdf = 'PBKDF2-HMAC-SHA256';
  static const String associatedData = 'chatterbox.keywrap.v1';

  /// The shortest user-chosen passphrase accepted by [wrapSecret].
  ///
  /// Recovery codes have their own length rules; this applies only to the
  /// free-form passphrase path used by web storage.
  static const int minPassphraseLength = 8;

  /// Whether [passphrase] may wrap a key.
  ///
  /// The value is used exactly as typed: no trimming, case folding or alias
  /// mapping, so whitespace is significant.
  static bool isValidPassphrase(String passphrase) =>
      passphrase.length >= minPassphraseLength;

  /// A corrupt envelope must not make the UI spin on an absurd iteration
  /// count. Far above any plausible local value.
  static const int maxIterations = 1000000;

  static const int _saltLength = 16;
  static const int _nonceLength = 12;
  static const int _keyLength = 32;
  static const int _tagLength = 16;
  static const int _macSizeBits = _tagLength * 8;

  static final Uint8List _associatedDataBytes = Uint8List.fromList(
    utf8.encode(associatedData),
  );

  final int iterations;
  final Random _random;

  /// Encrypts [key] under a recovery code, returning the JSON envelope.
  ///
  /// Throws [ArgumentError] for a wrong-length key or an invalid code; the
  /// message never repeats the key or the code.
  String wrap(Uint8List key, String secret) {
    final String? canonical = normalizeRecoveryCode(secret);
    if (canonical == null) {
      throw ArgumentError.value('secret', 'secret', 'Invalid recovery code');
    }
    return _wrap(key, canonical);
  }

  /// Recovers a key wrapped with a recovery code, or null.
  Uint8List? unwrap(String wrapped, String secret) {
    final String? canonical = normalizeRecoveryCode(secret);
    if (canonical == null) return null;
    return _unwrap(wrapped, canonical);
  }

  /// Encrypts [key] under an arbitrary UTF-8 [passphrase].
  ///
  /// The passphrase is used exactly as typed, including internal, leading and
  /// trailing spaces; it must be at least [minPassphraseLength] characters.
  /// The envelope format is identical to the recovery-code path: PBKDF2
  /// stretches the passphrase and AES-256-GCM authenticates the wrapped key.
  ///
  /// Throws [ArgumentError] for a short passphrase or a wrong-length key; the
  /// message never repeats either secret.
  String wrapSecret(Uint8List key, String secret) {
    if (!isValidPassphrase(secret)) {
      throw ArgumentError.value(
        secret.length,
        'secret',
        'A passphrase must be at least $minPassphraseLength characters',
      );
    }
    return _wrap(key, secret);
  }

  /// Recovers a passphrase-wrapped key, or null for a short/wrong passphrase
  /// or a damaged envelope.
  Uint8List? unwrapSecret(String wrapped, String secret) {
    if (!isValidPassphrase(secret)) return null;
    return _unwrap(wrapped, secret);
  }

  String _wrap(Uint8List key, String passphrase) {
    if (key.length != _keyLength) {
      throw ArgumentError.value(
        key.length,
        'key',
        'AES-256-GCM requires a $_keyLength-byte key',
      );
    }
    final Uint8List salt = _randomBytes(_saltLength);
    final Uint8List nonce = _randomBytes(_nonceLength);
    final Uint8List derived = _derive(passphrase, salt, iterations);
    final GCMBlockCipher cipher = GCMBlockCipher(AESEngine())..init(
      true,
      AEADParameters(
        KeyParameter(derived),
        _macSizeBits,
        nonce,
        _associatedDataBytes,
      ),
    );
    final Uint8List ciphertext = cipher.process(Uint8List.fromList(key));
    return jsonEncode(<String, Object>{
      'v': version,
      'kdf': kdf,
      'i': iterations,
      's': base64Encode(salt),
      'n': base64Encode(nonce),
      'c': base64Encode(ciphertext),
    });
  }

  Uint8List? _unwrap(String wrapped, String passphrase) {
    try {
      final Object? decoded = jsonDecode(wrapped);
      if (decoded is! Map) return null;
      if (decoded['v'] != version || decoded['kdf'] != kdf) return null;
      final Object? storedIterations = decoded['i'];
      if (storedIterations is! int ||
          storedIterations < 1 ||
          storedIterations > maxIterations) {
        return null;
      }
      final Uint8List salt = base64Decode(decoded['s']! as String);
      final Uint8List nonce = base64Decode(decoded['n']! as String);
      final Uint8List ciphertext = base64Decode(decoded['c']! as String);
      if (salt.length != _saltLength ||
          nonce.length != _nonceLength ||
          ciphertext.length != _keyLength + _tagLength) {
        return null;
      }
      final Uint8List derived = _derive(passphrase, salt, storedIterations);
      final GCMBlockCipher cipher = GCMBlockCipher(AESEngine())..init(
        false,
        AEADParameters(
          KeyParameter(derived),
          _macSizeBits,
          nonce,
          _associatedDataBytes,
        ),
      );
      final Uint8List plain = cipher.process(ciphertext);
      if (plain.length != _keyLength) return null;
      return Uint8List.fromList(plain);
    } catch (_) {
      // Wrong password, tampered ciphertext or malformed JSON: never leak
      // details and never return partial plaintext.
      return null;
    }
  }

  /// PBKDF2-HMAC-SHA256 derivation, exposed for known-answer tests.
  static Uint8List deriveKey(String secret, Uint8List salt, int iterations) =>
      _derive(secret, salt, iterations);

  static Uint8List _derive(String secret, Uint8List salt, int iterations) {
    final PBKDF2KeyDerivator derivator = PBKDF2KeyDerivator(
      HMac(SHA256Digest(), 64),
    )..init(Pbkdf2Parameters(salt, iterations, _keyLength));
    return derivator.process(Uint8List.fromList(utf8.encode(secret)));
  }

  Uint8List _randomBytes(int length) {
    return Uint8List.fromList(<int>[
      for (var i = 0; i < length; i++) _random.nextInt(256),
    ]);
  }
}

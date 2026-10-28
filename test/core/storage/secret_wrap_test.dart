import 'dart:convert';
import 'dart:typed_data';

import 'package:chat_ai_app/core/data/crypto/secret_wrap.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_test/flutter_test.dart';

void main() {
  Uint8List key([int seed = 0]) => Uint8List.fromList(<int>[
    for (var i = 0; i < 32; i++) (i * 7 + seed) & 0xff,
  ]);

  String canonicalCode() =>
      ('0123456789ABCDEFGHJKMNPQRSTVWXYZ' * 2).substring(0, 52);

  String tamper(String value) {
    final Uint8List bytes = base64Decode(value);
    bytes[0] ^= 0x01;
    return base64Encode(bytes);
  }

  group('recovery code format', () {
    test('generates 13 four-character Crockford groups', () {
      final code = generateRecoveryCode();

      expect(code, hasLength(64));
      expect(
        code,
        matches(RegExp(r'^[0-9A-HJKMNP-TV-Z]{4}(-[0-9A-HJKMNP-TV-Z]{4}){12}$')),
      );
    });

    test('generates a different code every time', () {
      expect(generateRecoveryCode(), isNot(generateRecoveryCode()));
    });

    test('normalizes case, separators and Crockford aliases', () {
      final canonical = canonicalCode();
      final mangled = canonical
          .toLowerCase()
          .replaceRange(0, 1, 'o')
          .replaceRange(1, 2, 'i');
      final spaced = mangled.split('').join(' ');

      final normalized = normalizeRecoveryCode(spaced);

      expect(normalized, canonical);
      expect(normalized, hasLength(52));
      expect(
        normalizeRecoveryCode(canonical.replaceRange(1, 2, 'l')),
        canonical,
      );
    });

    test('accepts a grouped code', () {
      final canonical = canonicalCode();
      final grouped = <String>[
        for (var i = 0; i < canonical.length; i += 4)
          canonical.substring(i, i + 4),
      ].join('-');

      expect(normalizeRecoveryCode(grouped), canonical);
    });

    test('rejects wrong lengths and unsupported characters', () {
      final canonical = canonicalCode();
      expect(normalizeRecoveryCode(canonical.substring(1)), isNull);
      expect(normalizeRecoveryCode('${canonical}0'), isNull);
      expect(normalizeRecoveryCode(canonical.replaceRange(0, 1, 'U')), isNull);
      expect(normalizeRecoveryCode(''), isNull);
    });
  });

  group('KeyWrap', () {
    test('round-trips a key with the generated code', () {
      final secret = generateRecoveryCode();
      final wrap = KeyWrap(iterations: 32);

      final wrapped = wrap.wrap(key(), secret);

      expect(wrap.unwrap(wrapped, secret), key());
    });

    test('unwraps when the user retypes the code with aliases or spaces', () {
      final secret = generateRecoveryCode();
      final wrap = KeyWrap(iterations: 32);
      final wrapped = wrap.wrap(key(), secret);
      final retyped = secret.toLowerCase().replaceAll('-', ' ');

      expect(wrap.unwrap(wrapped, retyped), key());
    });

    test('returns null for a wrong code without throwing', () {
      final wrap = KeyWrap(iterations: 32);
      final wrapped = wrap.wrap(key(), generateRecoveryCode());

      expect(wrap.unwrap(wrapped, generateRecoveryCode()), isNull);
    });

    test('returns null for a malformed code', () {
      final wrap = KeyWrap(iterations: 32);
      final wrapped = wrap.wrap(key(), generateRecoveryCode());

      expect(wrap.unwrap(wrapped, 'not-a-code'), isNull);
      expect(wrap.unwrap(wrapped, ''), isNull);
    });

    test('returns null when the ciphertext is tampered with', () {
      final secret = generateRecoveryCode();
      final wrap = KeyWrap(iterations: 32);
      final wrapped = wrap.wrap(key(), secret);
      final decoded = jsonDecode(wrapped) as Map<String, Object?>;
      final ciphertext = decoded['c']! as String;
      decoded['c'] = tamper(ciphertext);

      expect(wrap.unwrap(jsonEncode(decoded), secret), isNull);
    });

    test('returns null when the salt or nonce is tampered with', () {
      final secret = generateRecoveryCode();
      final wrap = KeyWrap(iterations: 32);
      final wrapped = wrap.wrap(key(), secret);

      for (final field in <String>['s', 'n', 'i']) {
        final decoded = jsonDecode(wrapped) as Map<String, Object?>;
        if (field == 'i') {
          decoded[field] = 33;
        } else {
          final value = decoded[field]! as String;
          decoded[field] = tamper(value);
        }
        expect(
          wrap.unwrap(jsonEncode(decoded), secret),
          isNull,
          reason: 'tampering with $field must fail authentication',
        );
      }
    });

    test('returns null for malformed, future or foreign envelopes', () {
      final secret = generateRecoveryCode();
      final wrap = KeyWrap(iterations: 32);
      final wrapped = wrap.wrap(key(), secret);
      final decoded = jsonDecode(wrapped) as Map<String, Object?>;

      expect(wrap.unwrap('not json', secret), isNull);
      expect(wrap.unwrap('{}', secret), isNull);
      expect(
        wrap.unwrap(jsonEncode(<String, Object?>{...decoded, 'v': 2}), secret),
        isNull,
      );
      expect(
        wrap.unwrap(
          jsonEncode(<String, Object?>{...decoded, 'kdf': 'OTHER'}),
          secret,
        ),
        isNull,
      );
    });

    test('records the injected iteration count in the envelope', () {
      final wrap = KeyWrap(iterations: 7);
      final decoded =
          jsonDecode(wrap.wrap(key(), generateRecoveryCode()))
              as Map<String, Object?>;

      expect(decoded['v'], 1);
      expect(decoded['kdf'], 'PBKDF2-HMAC-SHA256');
      expect(decoded['i'], 7);
      expect(base64Decode(decoded['s']! as String), hasLength(16));
      expect(base64Decode(decoded['n']! as String), hasLength(12));
    });

    test('uses a fresh salt and nonce for every wrap', () {
      final secret = generateRecoveryCode();
      final wrap = KeyWrap(iterations: 7);
      final first =
          jsonDecode(wrap.wrap(key(), secret)) as Map<String, Object?>;
      final second =
          jsonDecode(wrap.wrap(key(), secret)) as Map<String, Object?>;

      expect(first['s'], isNot(second['s']));
      expect(first['n'], isNot(second['n']));
      expect(first['c'], isNot(second['c']));
    });

    test('never embeds the key or code in the envelope or errors', () {
      final secret = generateRecoveryCode();
      final wrap = KeyWrap(iterations: 7);
      final rawKey = key();
      final wrapped = wrap.wrap(rawKey, secret);

      expect(wrapped, isNot(contains(secret)));
      expect(wrapped, isNot(contains(base64Encode(rawKey))));
      expect(
        wrapped,
        isNot(contains(rawKey.map((b) => b.toRadixString(16)).join())),
      );

      Object? error;
      try {
        wrap.wrap(Uint8List(3), secret);
      } on Object catch (caught) {
        error = caught;
      }
      expect(error, isA<ArgumentError>());
      expect(error.toString(), isNot(contains(secret)));
    });

    test('production defaults to 210000 PBKDF2 iterations', () {
      final decoded =
          jsonDecode(KeyWrap().wrap(key(), generateRecoveryCode()))
              as Map<String, Object?>;

      expect(decoded['i'], 210000);
    }, timeout: const Timeout(Duration(minutes: 2)));
  });

  group('passphrase wrap', () {
    const String passphrase = 'correct horse  battery staple';

    test('round-trips with internal spaces and unicode', () {
      final wrap = KeyWrap(iterations: 7);
      for (final secret in <String>[passphrase, 'مفتاح سري 密钥 🔑']) {
        final wrapped = wrap.wrapSecret(key(), secret);

        expect(wrap.unwrapSecret(wrapped, secret), key());
      }
    });

    test('accepts an exactly eight-character passphrase', () {
      final wrap = KeyWrap(iterations: 7);
      final wrapped = wrap.wrapSecret(key(), '12345678');

      expect(wrap.unwrapSecret(wrapped, '12345678'), key());
    });

    test('rejects empty and short passphrases', () {
      final wrap = KeyWrap(iterations: 7);
      final wrapped = wrap.wrapSecret(key(), passphrase);

      for (final tooShort in <String>['', 'short', '1234567']) {
        expect(
          () => wrap.wrapSecret(key(), tooShort),
          throwsA(isA<ArgumentError>()),
          reason: 'wrapping with "$tooShort" must be refused',
        );
        expect(
          wrap.unwrapSecret(wrapped, tooShort),
          isNull,
          reason: 'unwrapping with "$tooShort" must fail closed',
        );
      }
    });

    test('returns null for a wrong passphrase', () {
      final wrap = KeyWrap(iterations: 7);
      final wrapped = wrap.wrapSecret(key(), passphrase);

      expect(
        wrap.unwrapSecret(wrapped, 'correct horse  battery stapl3'),
        isNull,
      );
    });

    test('never trims or collapses passphrase whitespace', () {
      final wrap = KeyWrap(iterations: 7);
      final padded = wrap.wrapSecret(key(), '  padded passphrase  ');
      final doubled = wrap.wrapSecret(key(), 'two  spaces');

      expect(wrap.unwrapSecret(padded, '  padded passphrase  '), key());
      expect(wrap.unwrapSecret(padded, 'padded passphrase'), isNull);
      expect(wrap.unwrapSecret(doubled, 'two spaces'), isNull);
    });

    test('returns null when the envelope is tampered with', () {
      final wrap = KeyWrap(iterations: 7);
      final wrapped = wrap.wrapSecret(key(), passphrase);

      for (final field in <String>['s', 'n', 'i', 'c']) {
        final decoded = jsonDecode(wrapped) as Map<String, Object?>;
        if (field == 'i') {
          decoded[field] = 8;
        } else {
          final value = decoded[field]! as String;
          decoded[field] = tamper(value);
        }
        expect(
          wrap.unwrapSecret(jsonEncode(decoded), passphrase),
          isNull,
          reason: 'tampering with $field must fail authentication',
        );
      }
    });

    test('uses the same envelope format and injected iterations', () {
      final decoded =
          jsonDecode(KeyWrap(iterations: 7).wrapSecret(key(), passphrase))
              as Map<String, Object?>;

      expect(decoded['v'], 1);
      expect(decoded['kdf'], 'PBKDF2-HMAC-SHA256');
      expect(decoded['i'], 7);
      expect(base64Decode(decoded['s']! as String), hasLength(16));
      expect(base64Decode(decoded['n']! as String), hasLength(12));
    });

    test('never embeds the key or passphrase in the envelope', () {
      final wrap = KeyWrap(iterations: 7);
      final rawKey = key();
      final wrapped = wrap.wrapSecret(rawKey, passphrase);

      expect(wrapped, isNot(contains(passphrase)));
      expect(wrapped, isNot(contains(base64Encode(rawKey))));
      expect(
        wrapped,
        isNot(contains(rawKey.map((b) => b.toRadixString(16)).join())),
      );
    });

    test('a short-passphrase error never repeats the passphrase', () {
      Object? error;
      try {
        KeyWrap(iterations: 7).wrapSecret(key(), 'tiny');
      } on Object catch (caught) {
        error = caught;
      }

      expect(error, isA<ArgumentError>());
      expect(error.toString(), isNot(contains('tiny')));
    });

    test('PBKDF2-HMAC-SHA256 matches a known vector', () {
      final derived = KeyWrap.deriveKey(
        'password',
        Uint8List.fromList(utf8.encode('salt')),
        1,
      );
      expect(
        derived.map((b) => b.toRadixString(16).padLeft(2, '0')).join(),
        '120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b',
      );
    });

    test('a corrupt absurd iteration count is rejected without running it', () {
      final code = canonicalCode();
      final wrap = KeyWrap(iterations: 7);
      final decoded =
          jsonDecode(wrap.wrap(key(), code)) as Map<String, Object?>;
      decoded['i'] = KeyWrap.maxIterations + 1;

      expect(wrap.unwrap(jsonEncode(decoded), code), isNull);
    });
  });

  group('async KDF', () {
    const String secret = 'correct horse  battery staple';

    test('the offload default follows the platform', () {
      expect(KeyWrap().offloadKdf, !kIsWeb);
      expect(KeyWrap(offloadKdf: false).offloadKdf, isFalse);
      expect(KeyWrap(offloadKdf: true).offloadKdf, isTrue);
    });

    test('async derive returns the sync bytes inline and off-thread', () async {
      final salt = Uint8List.fromList(utf8.encode('salt'));
      final expected = KeyWrap.deriveKey('password', salt, 1);

      expect(
        expected.map((b) => b.toRadixString(16).padLeft(2, '0')).join(),
        '120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b',
      );
      expect(
        await KeyWrap.deriveKeyAsync('password', salt, 1, offloadKdf: false),
        expected,
      );
      expect(await KeyWrap.deriveKeyAsync('password', salt, 1), expected);
    });

    test('async wrap round-trips a recovery code', () async {
      final wrap = KeyWrap(iterations: 7);
      final code = generateRecoveryCode();

      final wrapped = await wrap.wrapAsync(key(), code);

      expect(await wrap.unwrapAsync(wrapped, code), key());
      expect(wrap.unwrap(wrapped, code), key());
    });

    test(
      'async passphrase wrap round-trips and rejects a wrong secret',
      () async {
        final wrap = KeyWrap(iterations: 7);

        final wrapped = await wrap.wrapSecretAsync(key(), secret);

        expect(await wrap.unwrapSecretAsync(wrapped, secret), key());
        expect(await wrap.unwrapSecretAsync(wrapped, '$secret!'), isNull);
        expect(wrap.unwrapSecret(wrapped, secret), key());
      },
    );

    test('async and sync envelopes are structurally identical', () async {
      final wrap = KeyWrap(iterations: 7);
      final code = canonicalCode();
      final syncMap =
          jsonDecode(wrap.wrap(key(), code)) as Map<String, Object?>;
      final asyncMap =
          jsonDecode(await wrap.wrapAsync(key(), code)) as Map<String, Object?>;

      expect(asyncMap.keys, syncMap.keys);
      expect(asyncMap['v'], syncMap['v']);
      expect(asyncMap['kdf'], syncMap['kdf']);
      expect(asyncMap['i'], syncMap['i']);
      expect(base64Decode(asyncMap['s']! as String), hasLength(16));
      expect(base64Decode(asyncMap['n']! as String), hasLength(12));
      expect(base64Decode(asyncMap['c']! as String), hasLength(48));
    });

    test('async unwrap rejects tampering, a bad code and junk', () async {
      final wrap = KeyWrap(iterations: 7);
      final code = generateRecoveryCode();
      final wrapped = await wrap.wrapAsync(key(), code);
      final decoded = jsonDecode(wrapped) as Map<String, Object?>;
      decoded['c'] = tamper(decoded['c']! as String);

      expect(await wrap.unwrapAsync(jsonEncode(decoded), code), isNull);
      expect(await wrap.unwrapAsync(wrapped, 'not-a-code'), isNull);
      expect(await wrap.unwrapAsync('not json', code), isNull);
    });
  });
}

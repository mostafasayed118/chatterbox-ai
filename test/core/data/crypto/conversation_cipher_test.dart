import 'dart:convert';
import 'dart:typed_data';

import 'package:chat_ai_app/core/data/crypto/conversation_cipher.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Uint8List key([int seed = 0]) =>
      Uint8List.fromList(<int>[for (var i = 0; i < 32; i++) (i + seed) & 0xff]);

  Map<String, Object?> envelopeParts(String envelope) =>
      jsonDecode(envelope) as Map<String, Object?>;

  String withMutatedCipherByte(String envelope, int index) {
    final parts = envelopeParts(envelope);
    final bytes = base64Decode(parts['c']! as String);
    bytes[index] ^= 0x01;
    return jsonEncode(<String, Object?>{...parts, 'c': base64Encode(bytes)});
  }

  group('ConversationCipher', () {
    test('round-trips a UTF-8 conversation payload', () {
      final cipher = ConversationCipher(key());
      const plaintext =
          '{"id":"a","title":"رسالة سرية","messages":[{"text":"hello 🔐"}]}';

      final envelope = cipher.encrypt(plaintext);

      expect(envelope, isNot(contains('رسالة سرية')));
      expect(envelope, isNot(contains('hello')));
      expect(cipher.isEnvelope(envelope), isTrue);
      expect(cipher.decryptRecord(envelope), plaintext);
    });

    test('uses a different nonce for every encryption', () {
      final cipher = ConversationCipher(key());

      final first = envelopeParts(cipher.encrypt('same'));
      final second = envelopeParts(cipher.encrypt('same'));

      expect(first['n'], isNot(second['n']));
      expect(first['c'], isNot(second['c']));
    });

    test('passes legacy plaintext through unchanged', () {
      final cipher = ConversationCipher(key());
      const legacy = '{"id":"a","messages":[]}';

      expect(cipher.decryptRecord(legacy), legacy);
      expect(cipher.decryptRecord('not-json'), 'not-json');
      expect(cipher.isEnvelope(legacy), isFalse);
    });

    test('recognizes only its own envelope shape', () {
      final cipher = ConversationCipher(key());
      final envelope = cipher.encrypt('payload');

      expect(ConversationCipher.looksLikeEnvelope(envelope), isTrue);
      expect(
        ConversationCipher.looksLikeEnvelope(
          '{"v":2,"alg":"A256GCM","n":"AAAAAAAAAAAAAAAA"}',
        ),
        isFalse,
      );
      expect(
        ConversationCipher.looksLikeEnvelope(
          '{"v":2,"alg":"A128GCM","n":"AAAAAAAAAAAAAAAA","c":"AAAA"}',
        ),
        isFalse,
      );
      expect(ConversationCipher.looksLikeEnvelope('{"id":"a"}'), isFalse);
      expect(ConversationCipher.looksLikeEnvelope('nonsense'), isFalse);
    });

    test(
      'separates exact envelopes from damaged or future envelope-like data',
      () {
        final cipher = ConversationCipher(key());
        final parts = envelopeParts(cipher.encrypt('payload'));

        expect(cipher.isEnvelopeLike(jsonEncode(parts)), isTrue);
        expect(
          ConversationCipher.looksLikeEnvelopeLike(
            jsonEncode(<String, Object?>{...parts, 'alg': 'A128GCM'}),
          ),
          isTrue,
        );
        expect(
          cipher.isEnvelopeLike(
            jsonEncode(<String, Object?>{...parts, 'v': 3}),
          ),
          isTrue,
        );
        expect(
          cipher.isEnvelopeLike(
            jsonEncode(<String, Object?>{'v': 2, 'alg': 'A256GCM'}),
          ),
          isTrue,
        );
        expect(cipher.isEnvelopeLike('{"id":"a"}'), isFalse);
        expect(cipher.isEnvelopeLike('nonsense'), isFalse);
      },
    );

    test('never returns envelope-like damaged data as plaintext', () {
      final cipher = ConversationCipher(key());
      final parts = envelopeParts(cipher.encrypt('payload'));
      final damaged = <String>[
        jsonEncode(<String, Object?>{...parts, 'alg': 'A128GCM'}),
        jsonEncode(<String, Object?>{...parts, 'v': 3}),
        jsonEncode(<String, Object?>{'v': 2, 'alg': 'A256GCM'}),
      ];

      for (final raw in damaged) {
        expect(cipher.isEnvelope(raw), isFalse);
        expect(
          cipher.decryptRecord(raw),
          isNull,
          reason: 'envelope-like data must never pass through as plaintext',
        );
      }
    });

    test('returns null for a tampered ciphertext', () {
      final cipher = ConversationCipher(key());
      final envelope = cipher.encrypt('a long enough secret payload');

      expect(cipher.isEnvelope(withMutatedCipherByte(envelope, 0)), isTrue);
      expect(cipher.decryptRecord(withMutatedCipherByte(envelope, 0)), isNull);
    });

    test('returns null for a tampered authentication tag', () {
      final cipher = ConversationCipher(key());
      final envelope = cipher.encrypt('a long enough secret payload');
      final ciphertext = base64Decode(envelopeParts(envelope)['c']! as String);

      final tampered = withMutatedCipherByte(envelope, ciphertext.length - 1);

      expect(cipher.decryptRecord(tampered), isNull);
    });

    test('returns null when decrypted with the wrong key', () {
      final envelope = ConversationCipher(key()).encrypt('secret');

      expect(
        ConversationCipher(key(1)).decryptRecord(envelope),
        isNull,
        reason: 'a lost or replaced key must not return garbage plaintext',
      );
    });

    test('rejects a key that is not 32 bytes', () {
      expect(
        () => ConversationCipher(Uint8List(16)),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () => ConversationCipher(Uint8List(31)),
        throwsA(isA<ArgumentError>()),
      );
    });
  });
}

import 'dart:convert';
import 'dart:typed_data';

import 'package:chat_ai_app/core/data/crypto/conversation_cipher.dart';
import 'package:chat_ai_app/features/chat/data/datasources/conversation_key_verifier_impl.dart';
import 'package:chat_ai_app/features/chat/domain/ports/conversation_store.dart';
import 'package:chat_ai_app/features/recovery/data/recovery_code_service.dart';
import 'package:chat_ai_app/core/data/crypto/secret_wrap.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Preferences whose writes can be refused, like a full disk.
class _RefusingPreferences implements SharedPreferences {
  _RefusingPreferences(this.values, {this.failWrites = false});

  final Map<String, Object> values;
  bool failWrites;

  @override
  Object? get(String key) => values[key];

  @override
  String? getString(String key) => values[key] as String?;

  @override
  bool? getBool(String key) => values[key] as bool?;

  @override
  Set<String> getKeys() => Set<String>.from(values.keys);

  @override
  bool containsKey(String key) => values.containsKey(key);

  @override
  Future<bool> setString(String key, String value) async {
    if (failWrites) return false;
    values[key] = value;
    return true;
  }

  @override
  Future<bool> setBool(String key, bool value) async {
    if (failWrites) return false;
    values[key] = value;
    return true;
  }

  @override
  Future<bool> remove(String key) async {
    if (failWrites) return false;
    values.remove(key);
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Uint8List key([int seed = 0]) => Uint8List.fromList(<int>[
    for (var i = 0; i < 32; i++) (i * 5 + seed) & 0xff,
  ]);

  Future<SharedPreferences> emptyPreferences() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    return SharedPreferences.getInstance();
  }

  group('RecoveryCodeService', () {
    test(
      'configure wraps the conversation key and stores only the envelope',
      () async {
        final prefs = await emptyPreferences();
        final service = RecoveryCodeService(
          cipher: ConversationCipher(key(9)),
          preferences: prefs,
          keyWrap: KeyWrap(iterations: 7),
        );
        final code = service.generateCode();

        final saved = await service.configure(code);

        expect(saved, isTrue);
        expect(service.isConfigured, isTrue);
        expect(service.isSkipped, isFalse);
        final wrapped = prefs.getString(RecoveryCodeStore.wrappedKey);
        expect(wrapped, isNotNull);
        expect(wrapped, isNot(contains(code)));
        expect(wrapped, isNot(contains(base64Encode(key(9)))));
        expect(
          KeyWrap(iterations: 7).unwrap(wrapped!, code),
          key(9),
          reason: 'the stored envelope must recover the live data key',
        );
      },
    );

    test('configure accepts a retyped code with aliases and spaces', () async {
      final prefs = await emptyPreferences();
      final service = RecoveryCodeService(
        cipher: ConversationCipher(key(9)),
        preferences: prefs,
        keyWrap: KeyWrap(iterations: 7),
      );
      final code = service.generateCode();
      final retyped = code.toLowerCase().replaceAll('-', ' ');

      expect(await service.configure(retyped), isTrue);
      expect(service.isConfigured, isTrue);
      expect(
        KeyWrap(
          iterations: 7,
        ).unwrap(prefs.getString(RecoveryCodeStore.wrappedKey)!, code),
        key(9),
      );
    });

    test('configure does nothing without a conversation cipher', () async {
      final prefs = await emptyPreferences();
      final service = RecoveryCodeService(
        cipher: null,
        preferences: prefs,
        keyWrap: KeyWrap(iterations: 7),
      );

      expect(await service.configure(service.generateCode()), isFalse);
      expect(service.isConfigured, isFalse);
      expect(prefs.getString(RecoveryCodeStore.wrappedKey), isNull);
    });

    test(
      'configure rejects an invalid code without storing anything',
      () async {
        final prefs = await emptyPreferences();
        final service = RecoveryCodeService(
          cipher: ConversationCipher(key(9)),
          preferences: prefs,
          keyWrap: KeyWrap(iterations: 7),
        );

        expect(await service.configure('not-a-code'), isFalse);
        expect(service.isConfigured, isFalse);
        expect(prefs.getString(RecoveryCodeStore.wrappedKey), isNull);
      },
    );

    test('skip is visible and leaves no envelope', () async {
      final prefs = await emptyPreferences();
      final service = RecoveryCodeService(
        cipher: ConversationCipher(key(9)),
        preferences: prefs,
        keyWrap: KeyWrap(iterations: 7),
      );

      expect(await service.skip(), isTrue);

      expect(service.isSkipped, isTrue);
      expect(service.isConfigured, isFalse);
      expect(prefs.getBool(RecoveryCodeStore.skippedKey), isTrue);
      expect(prefs.getString(RecoveryCodeStore.wrappedKey), isNull);
    });

    test('configuring clears an earlier skip', () async {
      final prefs = await emptyPreferences();
      final service = RecoveryCodeService(
        cipher: ConversationCipher(key(9)),
        preferences: prefs,
        keyWrap: KeyWrap(iterations: 7),
      );
      await service.skip();

      expect(await service.configure(service.generateCode()), isTrue);

      expect(service.isSkipped, isFalse);
      expect(service.isConfigured, isTrue);
    });

    test(
      'regenerating replaces the envelope and invalidates the old code',
      () async {
        final prefs = await emptyPreferences();
        final service = RecoveryCodeService(
          cipher: ConversationCipher(key(9)),
          preferences: prefs,
          keyWrap: KeyWrap(iterations: 7),
        );
        final first = service.generateCode();
        final second = service.generateCode();
        await service.configure(first);

        await service.configure(second);

        final wrapped = prefs.getString(RecoveryCodeStore.wrappedKey)!;
        expect(KeyWrap(iterations: 7).unwrap(wrapped, second), key(9));
        expect(KeyWrap(iterations: 7).unwrap(wrapped, first), isNull);
      },
    );

    test('a refused preference write reports failure', () async {
      final prefs = _RefusingPreferences(<String, Object>{}, failWrites: true);
      final service = RecoveryCodeService(
        cipher: ConversationCipher(key(9)),
        preferences: prefs,
        keyWrap: KeyWrap(iterations: 7),
      );

      expect(await service.configure(service.generateCode()), isFalse);
      expect(await service.skip(), isFalse);
      expect(service.isConfigured, isFalse);
    });
  });

  group('restoreConversationKeyFromCode', () {
    Future<String> blobFor(Uint8List dataKey, String code) async {
      return KeyWrap(iterations: 7).wrap(dataKey, code);
    }

    test('restores the data key and boot can reuse it', () async {
      final code = generateRecoveryCode();
      final prefs = _RefusingPreferences(<String, Object>{
        RecoveryCodeStore.wrappedKey: await blobFor(key(9), code),
      });
      final keyStore = MemoryConversationKeyStore();

      final restored = await restoreConversationKeyFromCode(
        preferences: prefs,
        code: code,
        verifier: ConversationKeyVerifierImpl(
          prefs,
          (key) => ConversationCipher(key),
        ),
        conversationKeyStore: keyStore,
        keyWrap: KeyWrap(iterations: 7),
      );

      expect(restored, isTrue);
      expect(keyStore.storedKey, key(9));
      final loaded = await keyStore.loadOrCreate(encryptedDataExists: true);
      expect(loaded.bytes, key(9));
    });

    test('a wrong code changes nothing', () async {
      final code = generateRecoveryCode();
      final prefs = _RefusingPreferences(<String, Object>{
        RecoveryCodeStore.wrappedKey: await blobFor(key(9), code),
      });
      final keyStore = MemoryConversationKeyStore(key());

      final restored = await restoreConversationKeyFromCode(
        preferences: prefs,
        code: generateRecoveryCode(),
        verifier: ConversationKeyVerifierImpl(
          prefs,
          (key) => ConversationCipher(key),
        ),
        conversationKeyStore: keyStore,
        keyWrap: KeyWrap(iterations: 7),
      );

      expect(restored, isFalse);
      expect(keyStore.storedKey, key());
    });

    test('no stored envelope means no recovery attempt', () async {
      final keyStore = MemoryConversationKeyStore(key());
      final prefs = _RefusingPreferences(<String, Object>{});

      final restored = await restoreConversationKeyFromCode(
        preferences: prefs,
        code: generateRecoveryCode(),
        verifier: ConversationKeyVerifierImpl(
          prefs,
          (key) => ConversationCipher(key),
        ),
        conversationKeyStore: keyStore,
        keyWrap: KeyWrap(iterations: 7),
      );

      expect(restored, isFalse);
      expect(keyStore.storedKey, key());
    });

    test('a damaged envelope is refused', () async {
      final code = generateRecoveryCode();
      final prefs = _RefusingPreferences(<String, Object>{
        RecoveryCodeStore.wrappedKey: '{"v":1,"kdf":"PBKDF2-HMAC-SHA256"}',
      });
      final keyStore = MemoryConversationKeyStore(key());

      final restored = await restoreConversationKeyFromCode(
        preferences: prefs,
        code: code,
        verifier: ConversationKeyVerifierImpl(
          prefs,
          (key) => ConversationCipher(key),
        ),
        conversationKeyStore: keyStore,
        keyWrap: KeyWrap(iterations: 7),
      );

      expect(restored, isFalse);
      expect(keyStore.storedKey, key());
    });

    test('a stale code cannot overwrite a key that opens live data', () async {
      final code = generateRecoveryCode();
      final live = key(2);
      final prefs = _RefusingPreferences(<String, Object>{
        RecoveryCodeStore.wrappedKey: await blobFor(key(1), code),
        ConversationStore.conversationKey('x'): ConversationCipher(
          live,
        ).encrypt('{"id":"x"}'),
      });
      final keyStore = MemoryConversationKeyStore();

      final restored = await restoreConversationKeyFromCode(
        preferences: prefs,
        code: code,
        verifier: ConversationKeyVerifierImpl(
          prefs,
          (key) => ConversationCipher(key),
        ),
        conversationKeyStore: keyStore,
        keyWrap: KeyWrap(iterations: 7),
      );

      expect(restored, isFalse);
      expect(keyStore.storedKey, isNull);
    });

    test('a secure-storage failure is reported without key material', () async {
      final code = generateRecoveryCode();
      final prefs = _RefusingPreferences(<String, Object>{
        RecoveryCodeStore.wrappedKey: await blobFor(key(9), code),
      });
      final keyStore = MemoryConversationKeyStore()..failWrites = 1;

      final restored = await restoreConversationKeyFromCode(
        preferences: prefs,
        code: code,
        verifier: ConversationKeyVerifierImpl(
          prefs,
          (key) => ConversationCipher(key),
        ),
        conversationKeyStore: keyStore,
        keyWrap: KeyWrap(iterations: 7),
      );

      expect(restored, isFalse);
      expect(keyStore.storedKey, isNull);
    });
  });
}

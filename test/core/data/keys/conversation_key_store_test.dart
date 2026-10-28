import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:chat_ai_app/core/data/crypto/conversation_cipher.dart';
import 'package:chat_ai_app/core/data/crypto/conversation_key_lock.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';

/// In-memory secure storage with an optional read delay.
class _MemorySecureValueStore implements SecureValueStore {
  _MemorySecureValueStore({this.readDelay = Duration.zero});

  final Map<String, String> values = <String, String>{};
  final Duration readDelay;
  int writes = 0;
  bool dropWrites = false;

  @override
  Future<String?> read(String key) async {
    if (readDelay > Duration.zero) await Future<void>.delayed(readDelay);
    return values[key];
  }

  @override
  Future<void> write(String key, String value) async {
    writes++;
    if (!dropWrites) values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}

/// A lock that never grants access, like a stuck cross-process lock.
class _TimeoutLock implements ConversationKeyLock {
  const _TimeoutLock();

  @override
  Future<T> run<T>(Future<T> Function() action) {
    throw TimeoutException('lock unavailable');
  }
}

/// A platform store that cannot answer, like a locked keychain.
class _ThrowingSecureStorage extends FlutterSecureStoragePlatform {
  @override
  Future<bool> containsKey({
    required String key,
    required Map<String, String> options,
  }) => throw StateError('keychain unavailable');

  @override
  Future<void> delete({
    required String key,
    required Map<String, String> options,
  }) => throw StateError('keychain unavailable');

  @override
  Future<void> deleteAll({required Map<String, String> options}) =>
      throw StateError('keychain unavailable');

  @override
  Future<String?> read({
    required String key,
    required Map<String, String> options,
  }) => throw StateError('keychain unavailable');

  @override
  Future<Map<String, String>> readAll({required Map<String, String> options}) =>
      throw StateError('keychain unavailable');

  @override
  Future<void> write({
    required String key,
    required String value,
    required Map<String, String> options,
  }) => throw StateError('keychain unavailable');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  group('MemoryConversationKeyStore', () {
    test('first boot creates a 32-byte key', () async {
      final store = MemoryConversationKeyStore();

      final result = await store.loadOrCreate(encryptedDataExists: false);

      expect(result.created, isTrue);
      expect(result.bytes, hasLength(32));
      expect(store.storedKey, result.bytes);
    });

    test('a second boot reuses the persisted key', () async {
      final store = MemoryConversationKeyStore();

      final first = await store.loadOrCreate(encryptedDataExists: false);
      final second = await store.loadOrCreate(encryptedDataExists: true);

      expect(second.created, isFalse);
      expect(second.bytes, first.bytes);
    });

    test('a missing key with encrypted records is a typed failure', () async {
      final store = MemoryConversationKeyStore();

      await expectLater(
        store.loadOrCreate(encryptedDataExists: true),
        throwsA(isA<ConversationKeyException>()),
      );
      expect(store.storedKey, isNull);
    });

    test('a transient failure can be retried successfully', () async {
      final store = MemoryConversationKeyStore()..failLoads = 1;

      await expectLater(
        store.loadOrCreate(encryptedDataExists: false),
        throwsA(isA<ConversationKeyException>()),
      );

      final retried = await store.loadOrCreate(encryptedDataExists: false);

      expect(retried.created, isTrue);
      expect(retried.bytes, hasLength(32));
      expect(store.storedKey, retried.bytes);
    });
  });

  group('SecureConversationKeyStore', () {
    test('first boot creates and persists a 32-byte base64 key', () async {
      const store = SecureConversationKeyStore();

      final result = await store.loadOrCreate(encryptedDataExists: false);

      expect(result.created, isTrue);
      expect(result.bytes, hasLength(32));
      final stored = await const FlutterSecureStorage().read(
        key: SecureConversationKeyStore.storageKey,
      );
      expect(base64Decode(stored!), result.bytes);
    });

    test('a second boot reuses the persisted key', () async {
      final first = await const SecureConversationKeyStore().loadOrCreate(
        encryptedDataExists: false,
      );

      final second = await const SecureConversationKeyStore().loadOrCreate(
        encryptedDataExists: true,
      );

      expect(second.created, isFalse);
      expect(second.bytes, first.bytes);
    });

    test('a missing key with encrypted records is a typed failure', () async {
      const store = SecureConversationKeyStore();

      await expectLater(
        store.loadOrCreate(encryptedDataExists: true),
        throwsA(isA<ConversationKeyException>()),
      );
      expect(
        await const FlutterSecureStorage().read(
          key: SecureConversationKeyStore.storageKey,
        ),
        isNull,
        reason: 'a lost key must not be replaced under existing ciphertext',
      );
    });

    test(
      'a corrupt stored key is a typed failure and is preserved with data',
      () async {
        FlutterSecureStorage.setMockInitialValues(<String, String>{
          SecureConversationKeyStore.storageKey: 'not-a-base64-key',
        });
        const store = SecureConversationKeyStore();

        await expectLater(
          store.loadOrCreate(encryptedDataExists: true),
          throwsA(isA<ConversationKeyException>()),
        );
        expect(
          await const FlutterSecureStorage().read(
            key: SecureConversationKeyStore.storageKey,
          ),
          'not-a-base64-key',
        );
      },
    );

    test(
      'a corrupt stored key is replaced when no ciphertext exists',
      () async {
        FlutterSecureStorage.setMockInitialValues(<String, String>{
          SecureConversationKeyStore.storageKey: 'not-a-base64-key',
        });
        const store = SecureConversationKeyStore();

        final result = await store.loadOrCreate(encryptedDataExists: false);

        expect(result.created, isTrue);
        expect(result.bytes, hasLength(32));
        final stored = await const FlutterSecureStorage().read(
          key: SecureConversationKeyStore.storageKey,
        );
        expect(base64Decode(stored!), result.bytes);
      },
    );

    test('a platform storage error becomes a typed failure', () async {
      FlutterSecureStoragePlatform.instance = _ThrowingSecureStorage();
      const store = SecureConversationKeyStore();

      await expectLater(
        store.loadOrCreate(encryptedDataExists: false),
        throwsA(isA<ConversationKeyException>()),
      );
    });

    test('a failed read-back is a typed failure', () async {
      final values = _MemorySecureValueStore()..dropWrites = true;
      final store = SecureConversationKeyStore(values);

      await expectLater(
        store.loadOrCreate(encryptedDataExists: false),
        throwsA(isA<ConversationKeyException>()),
      );
    });

    test('a lock timeout is a typed failure', () async {
      final store = SecureConversationKeyStore(
        _MemorySecureValueStore(),
        const _TimeoutLock(),
      );

      await expectLater(
        store.loadOrCreate(encryptedDataExists: false),
        throwsA(isA<ConversationKeyException>()),
      );
    });

    test('concurrent first launches create exactly one key', () async {
      final values = _MemorySecureValueStore(
        readDelay: const Duration(milliseconds: 20),
      );
      final lock = MemoryConversationKeyLock();
      final first = SecureConversationKeyStore(values, lock);
      final second = SecureConversationKeyStore(values, lock);

      final results = await Future.wait(<Future<ConversationKey>>[
        first.loadOrCreate(encryptedDataExists: false),
        second.loadOrCreate(encryptedDataExists: false),
      ]);

      expect(results[0].bytes, results[1].bytes);
      expect(results.where((key) => key.created), hasLength(1));
      expect(values.writes, 1);
    });

    test('deleteKey removes the secure value', () async {
      const store = SecureConversationKeyStore();
      await store.loadOrCreate(encryptedDataExists: false);

      await store.deleteKey();

      expect(
        await const FlutterSecureStorage().read(
          key: SecureConversationKeyStore.storageKey,
        ),
        isNull,
      );
    });
  });

  group('MemoryConversationKeyStore deleteKey', () {
    test('discards the in-memory key', () async {
      final store = MemoryConversationKeyStore();
      await store.loadOrCreate(encryptedDataExists: false);

      await store.deleteKey();

      expect(store.storedKey, isNull);
      final recreated = await store.loadOrCreate(encryptedDataExists: false);
      expect(recreated.created, isTrue);
    });
  });

  Uint8List key([int seed = 0]) => Uint8List.fromList(<int>[
    for (var i = 0; i < ConversationCipher.keyLength; i++)
      (i * 5 + seed) & 0xff,
  ]);

  group('MemoryConversationKeyStore restoreKey', () {
    test('replaces the stored key', () async {
      final store = MemoryConversationKeyStore(key());

      await store.restoreKey(key(9));

      expect(store.storedKey, key(9));
      final loaded = await store.loadOrCreate(encryptedDataExists: true);
      expect(loaded.created, isFalse);
      expect(loaded.bytes, key(9));
    });

    test('recovers a missing key that existing ciphertext needs', () async {
      final store = MemoryConversationKeyStore();

      await store.restoreKey(key(9));

      final loaded = await store.loadOrCreate(encryptedDataExists: true);
      expect(loaded.bytes, key(9));
    });

    test('rejects a key of the wrong length', () async {
      final store = MemoryConversationKeyStore();

      await expectLater(
        store.restoreKey(Uint8List(3)),
        throwsA(isA<ArgumentError>()),
      );
      expect(store.storedKey, isNull);
    });
  });

  group('SecureConversationKeyStore restoreKey', () {
    test('persists and read-back verifies the recovered key', () async {
      const store = SecureConversationKeyStore();

      await store.restoreKey(key(9));

      final stored = await const FlutterSecureStorage().read(
        key: SecureConversationKeyStore.storageKey,
      );
      expect(base64Decode(stored!), key(9));
    });

    test('overwrites an existing key', () async {
      const store = SecureConversationKeyStore();
      await store.loadOrCreate(encryptedDataExists: false);

      await store.restoreKey(key(9));

      final loaded = await store.loadOrCreate(encryptedDataExists: true);
      expect(loaded.created, isFalse);
      expect(loaded.bytes, key(9));
    });

    test(
      'a failed read-back is a typed failure without key material',
      () async {
        final values = _MemorySecureValueStore()..dropWrites = true;
        final store = SecureConversationKeyStore(values);
        final recovered = key(9);

        Object? error;
        try {
          await store.restoreKey(recovered);
        } on Object catch (caught) {
          error = caught;
        }

        expect(error, isA<ConversationKeyException>());
        expect(error.toString(), isNot(contains(base64Encode(recovered))));
      },
    );

    test('a lock timeout is a typed failure', () async {
      final store = SecureConversationKeyStore(
        _MemorySecureValueStore(),
        const _TimeoutLock(),
      );

      await expectLater(
        store.restoreKey(key(9)),
        throwsA(isA<ConversationKeyException>()),
      );
    });

    test('rejects a wrong-length key before touching secure storage', () async {
      final values = _MemorySecureValueStore();
      final store = SecureConversationKeyStore(values);

      await expectLater(
        store.restoreKey(Uint8List(3)),
        throwsA(isA<ArgumentError>()),
      );
      expect(values.writes, 0);
    });
  });
}

import 'package:chat_ai_app/core/ai/presentation/providers/ai_providers.dart';
import 'package:chat_ai_app/core/domain/ports/key_store.dart';
import 'package:chat_ai_app/core/data/keys/key_preferences.dart';
import 'package:chat_ai_app/core/data/keys/secure_key_store.dart';
import 'package:chat_ai_app/core/data/keys/memory_key_store.dart';
import 'package:chat_ai_app/core/data/keys/legacy_key_migration.dart';
import 'package:chat_ai_app/core/presentation/providers/key_store_providers.dart';
import 'package:chat_ai_app/core/presentation/providers/storage_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<SharedPreferences> _prefsWith(Map<String, Object> values) async {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

/// A store whose secure write fails.
class _FailingWriteStore extends MemoryKeyStore {
  @override
  Future<bool> write(String value) async => false;
}

/// A store that reports success but does not persist the value.
class _LostWriteStore extends MemoryKeyStore {
  @override
  Future<bool> write(String value) async => true;
}

/// A store whose delete cannot be confirmed, leaving the value behind.
class _FailingDeleteStore extends MemoryKeyStore {
  _FailingDeleteStore(this._residual);

  final String _residual;

  @override
  Future<String?> read() async => _residual;

  @override
  Future<bool> delete() async => false;
}

/// A store whose secure read is unavailable, while newer bytes may exist.
class _ThrowingReadStore extends MemoryKeyStore {
  _ThrowingReadStore(super.value);

  @override
  Future<String?> read() async =>
      throw StateError('keychain temporarily unavailable');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('migrateLegacyKey', () {
    test('removes the plaintext key after a confirmed write', () async {
      final SharedPreferences prefs = await _prefsWith(<String, Object>{
        'ai.api_key': '  rv_secret  ',
      });
      final MemoryKeyStore store = MemoryKeyStore();

      final LegacyKeyMigration migration = await migrateLegacyKey(prefs, store);

      expect(migration.storageFailed, isFalse);
      expect(migration.sessionKey, 'rv_secret');
      expect(store.value, 'rv_secret');
      expect(prefs.getString(SecureKeyStore.legacyPreferencesKey), isNull);
    });

    test('keeps the plaintext key when the secure write fails', () async {
      final SharedPreferences prefs = await _prefsWith(<String, Object>{
        'ai.api_key': 'rv_secret',
      });

      final LegacyKeyMigration migration = await migrateLegacyKey(
        prefs,
        _FailingWriteStore(),
      );

      expect(migration.storageFailed, isTrue);
      expect(migration.sessionKey, 'rv_secret');
      expect(
        prefs.getString(SecureKeyStore.legacyPreferencesKey),
        'rv_secret',
        reason: 'the plaintext copy is the only copy until a retry succeeds',
      );
    });

    test('keeps the plaintext key when the write does not read back', () async {
      final SharedPreferences prefs = await _prefsWith(<String, Object>{
        'ai.api_key': 'rv_secret',
      });

      final LegacyKeyMigration migration = await migrateLegacyKey(
        prefs,
        _LostWriteStore(),
      );

      expect(migration.storageFailed, isTrue);
      expect(prefs.getString(SecureKeyStore.legacyPreferencesKey), 'rv_secret');
    });

    test(
      'an existing secure key wins over the legacy plaintext copy',
      () async {
        final SharedPreferences prefs = await _prefsWith(<String, Object>{
          'ai.api_key': 'rv_legacy',
        });
        final MemoryKeyStore store = MemoryKeyStore('rv_current');

        final LegacyKeyMigration migration = await migrateLegacyKey(
          prefs,
          store,
        );

        expect(migration.sessionKey, 'rv_current');
        expect(migration.storageFailed, isFalse);
        expect(store.value, 'rv_current');
        expect(prefs.getString(SecureKeyStore.legacyPreferencesKey), isNull);
      },
    );

    test(
      'a failed secure read never overwrites the existing secure key',
      () async {
        final SharedPreferences prefs = await _prefsWith(<String, Object>{
          'ai.api_key': 'rv_legacy',
        });
        final _ThrowingReadStore store = _ThrowingReadStore('rv_current');

        final LegacyKeyMigration migration = await migrateLegacyKey(
          prefs,
          store,
        );

        expect(
          migration.storageFailed,
          isTrue,
          reason: 'an unreadable keychain cannot be treated as an empty one',
        );
        expect(
          migration.sessionKey,
          'rv_legacy',
          reason: 'the legacy copy still keeps this session usable',
        );
        expect(
          store.value,
          'rv_current',
          reason: 'the newer secure value must never be rolled back',
        );
        expect(
          prefs.getString(SecureKeyStore.legacyPreferencesKey),
          'rv_legacy',
          reason: 'the plaintext copy is kept for a later migration retry',
        );
      },
    );

    test(
      'readWithStatus distinguishes a failure from an empty store',
      () async {
        expect(
          (await MemoryKeyStore().readWithStatus()).failed,
          isFalse,
          reason: 'an empty store is a normal missing key, not a failure',
        );
        expect(
          (await MemoryKeyStore('rv_key').readWithStatus()).value,
          'rv_key',
        );
        final KeyReadResult failed =
            await _ThrowingReadStore('rv_key').readWithStatus();
        expect(failed.failed, isTrue);
        expect(failed.value, isNull);
      },
    );

    test(
      'a removal tombstone drops the legacy copy instead of importing it',
      () async {
        final SharedPreferences prefs = await _prefsWith(<String, Object>{
          'ai.api_key': 'rv_legacy',
          SecureKeyStore.clearedPreferencesKey: true,
        });
        final MemoryKeyStore store = MemoryKeyStore();

        final LegacyKeyMigration migration = await migrateLegacyKey(
          prefs,
          store,
        );

        expect(migration.sessionKey, isNull);
        expect(migration.storageFailed, isFalse);
        expect(store.value, isNull);
        expect(prefs.getString(SecureKeyStore.legacyPreferencesKey), isNull);
      },
    );

    test('does nothing when there is no legacy key', () async {
      final SharedPreferences prefs = await _prefsWith(<String, Object>{});
      final MemoryKeyStore store = MemoryKeyStore();

      final LegacyKeyMigration migration = await migrateLegacyKey(prefs, store);

      expect(migration.sessionKey, isNull);
      expect(migration.storageFailed, isFalse);
      expect(store.value, isNull);
    });

    test('ignores a whitespace-only legacy key', () async {
      final SharedPreferences prefs = await _prefsWith(<String, Object>{
        'ai.api_key': '   ',
      });
      final MemoryKeyStore store = MemoryKeyStore();

      final LegacyKeyMigration migration = await migrateLegacyKey(prefs, store);

      expect(migration.sessionKey, isNull);
      expect(migration.storageFailed, isFalse);
      expect(store.value, isNull);
    });
  });

  group('ApiKeyNotifier.clear', () {
    test('a removed legacy key cannot come back on the next launch', () async {
      final SharedPreferences prefs = await _prefsWith(<String, Object>{
        'ai.api_key': 'rv_legacy',
      });
      final _FailingWriteStore store = _FailingWriteStore();
      final LegacyKeyMigration migration = await migrateLegacyKey(prefs, store);
      expect(migration.sessionKey, 'rv_legacy');

      final ProviderContainer container = ProviderContainer(
        overrides: <Override>[
          sharedPreferencesProvider.overrideWithValue(prefs),
          keyStoreProvider.overrideWithValue(store),
          keyPreferencesProvider.overrideWithValue(KeyPreferences(prefs)),
          initialApiKeyProvider.overrideWithValue(migration.sessionKey ?? ''),
        ],
      );
      addTearDown(container.dispose);

      await container.read(apiKeyProvider.notifier).clear();

      expect(prefs.getString(SecureKeyStore.legacyPreferencesKey), isNull);
      expect(prefs.getBool(SecureKeyStore.clearedPreferencesKey), isTrue);
      expect(container.read(apiKeyProvider), isEmpty);

      final LegacyKeyMigration restarted = await migrateLegacyKey(prefs, store);
      expect(restarted.sessionKey, isNull);
      expect(store.value, isNull);
    });

    test(
      'a failed secure delete is reported; the tombstone still wins',
      () async {
        final SharedPreferences prefs = await _prefsWith(<String, Object>{});
        final _FailingDeleteStore store = _FailingDeleteStore('rv_residual');

        final ProviderContainer container = ProviderContainer(
          overrides: <Override>[
            sharedPreferencesProvider.overrideWithValue(prefs),
            keyStoreProvider.overrideWithValue(store),
            keyPreferencesProvider.overrideWithValue(KeyPreferences(prefs)),
          ],
        );
        addTearDown(container.dispose);

        await container.read(apiKeyProvider.notifier).clear();

        expect(container.read(keyStorageFailedProvider), isTrue);
        expect(
          prefs.getBool(SecureKeyStore.clearedPreferencesKey) ?? false,
          isTrue,
          reason: 'main() ignores the secure value when this is set',
        );

        final LegacyKeyMigration restarted = await migrateLegacyKey(
          prefs,
          store,
        );
        expect(restarted.sessionKey, isNull);
      },
    );
  });

  group('initialKeyStorageFailedProvider', () {
    test('seeds the failure signal from the migration outcome', () async {
      final SharedPreferences prefs = await _prefsWith(<String, Object>{
        'ai.api_key': 'rv_secret',
      });
      final LegacyKeyMigration migration = await migrateLegacyKey(
        prefs,
        _FailingWriteStore(),
      );

      final ProviderContainer container = ProviderContainer(
        overrides: <Override>[
          sharedPreferencesProvider.overrideWithValue(prefs),
          keyStoreProvider.overrideWithValue(_FailingWriteStore()),
          initialKeyStorageFailedProvider.overrideWithValue(
            migration.storageFailed,
          ),
        ],
      );
      addTearDown(container.dispose);

      expect(container.read(keyStorageFailedProvider), isTrue);
    });
  });

  group('MemoryKeyStore', () {
    test('reports write success', () async {
      final MemoryKeyStore store = MemoryKeyStore();

      expect(await store.write('k'), isTrue);
      expect(store.value, 'k');
    });
  });

  group('SecureKeyStore', () {
    test('reports failure when no platform keychain is available', () async {
      // The test VM has no keychain plugin registered, which is exactly the
      // degraded host this signal exists for.
      expect(await const SecureKeyStore().write('k'), isFalse);
    });
  });
}

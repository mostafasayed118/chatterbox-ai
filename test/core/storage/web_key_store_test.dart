import 'dart:convert';
import 'dart:typed_data';

import 'package:chat_ai_app/core/data/crypto/conversation_cipher.dart';
import 'package:chat_ai_app/features/chat/data/datasources/conversation_envelope_reader.dart';
import 'package:chat_ai_app/features/chat/domain/ports/conversation_store.dart';
import 'package:chat_ai_app/core/data/crypto/secret_wrap.dart';
import 'package:chat_ai_app/core/data/keys/web_key_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Preferences whose writes can be refused or silently dropped.
class _RefusingPreferences implements SharedPreferences {
  _RefusingPreferences(
    this.values, {
    this.failWrites = false,
    this.dropWrites = false,
  });

  final Map<String, Object> values;
  bool failWrites;
  bool dropWrites;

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
    if (dropWrites) return true;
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

  const String passphrase = 'correct horse battery';

  Future<SharedPreferences> prefs([
    Map<String, Object> values = const {},
  ]) async {
    SharedPreferences.setMockInitialValues(values);
    return SharedPreferences.getInstance();
  }

  WebKeyStore storeFor(SharedPreferences preferences) =>
      WebKeyStore(preferences, keyWrap: KeyWrap(iterations: 7));

  group('WebKeyStore', () {
    test('setup creates a 32-byte key that unlock recovers', () async {
      final preferences = await prefs();
      final store = storeFor(preferences);

      expect(store.isConfigured, isFalse);

      final key = await store.setup(passphrase);

      expect(key, isNotNull);
      expect(key, hasLength(32));
      expect(store.isConfigured, isTrue);
      expect(await store.unlock(passphrase), key);
    });

    test('the stored envelope holds no plaintext key or passphrase', () async {
      final preferences = await prefs();
      final store = storeFor(preferences);

      final key = (await store.setup(passphrase))!;
      final wrapped = preferences.getString(WebKeyStore.wrappedKey)!;

      expect(wrapped, isNot(contains(passphrase)));
      expect(wrapped, isNot(contains(base64Encode(key))));
      expect(
        wrapped,
        isNot(contains(key.map((byte) => byte.toRadixString(16)).join())),
      );
      expect(wrapped, startsWith('{'));
    });

    test('unlock returns null for a wrong, short or corrupt input', () async {
      final preferences = await prefs();
      final store = storeFor(preferences);
      await store.setup(passphrase);

      expect(await store.unlock('correct horse battery!'), isNull);
      expect(await store.unlock('short'), isNull);
      expect(await store.unlock(''), isNull);

      await preferences.setString(WebKeyStore.wrappedKey, 'not an envelope');
      expect(await store.unlock(passphrase), isNull);
    });

    test('unlock returns null before any setup', () async {
      final preferences = await prefs();
      final store = storeFor(preferences);

      expect(await store.unlock(passphrase), isNull);
    });

    test('setup refuses a short passphrase without writing', () async {
      final preferences = await prefs();
      final store = storeFor(preferences);

      expect(await store.setup('short'), isNull);
      expect(store.isConfigured, isFalse);
      expect(preferences.getKeys(), isEmpty);
    });

    test('rewrap moves the key to a new passphrase', () async {
      final preferences = await prefs();
      final store = storeFor(preferences);
      final key = (await store.setup('old passphrase'))!;

      expect(await store.rewrap('new passphrase 2', key), isTrue);

      expect(await store.unlock('old passphrase'), isNull);
      expect(await store.unlock('new passphrase 2'), key);
    });

    test('rewrap refuses a short passphrase and keeps the old one', () async {
      final preferences = await prefs();
      final store = storeFor(preferences);
      final key = (await store.setup(passphrase))!;

      expect(await store.rewrap('short', key), isFalse);

      expect(await store.unlock(passphrase), key);
    });

    test('rewrap refuses a wrong-length key and keeps the old one', () async {
      final preferences = await prefs();
      final store = storeFor(preferences);
      final key = (await store.setup(passphrase))!;

      expect(await store.rewrap('another passphrase', Uint8List(16)), isFalse);

      expect(await store.unlock(passphrase), key);
    });

    test('a refused setup write leaves no configured envelope', () async {
      final preferences = _RefusingPreferences(
        <String, Object>{},
        failWrites: true,
      );
      final store = storeFor(preferences);

      expect(await store.setup(passphrase), isNull);
      expect(store.isConfigured, isFalse);
      expect(preferences.values, isEmpty);
    });

    test('a silently dropped setup write is detected by read-back', () async {
      final preferences = _RefusingPreferences(
        <String, Object>{},
        dropWrites: true,
      );
      final store = storeFor(preferences);

      expect(await store.setup(passphrase), isNull);
      expect(store.isConfigured, isFalse);
    });

    test('a refused rewrap keeps the previous envelope usable', () async {
      final preferences = _RefusingPreferences(<String, Object>{});
      final store = storeFor(preferences);
      final key = (await store.setup(passphrase))!;

      preferences.failWrites = true;

      expect(await store.rewrap('another passphrase', key), isFalse);
      expect(await store.unlock(passphrase), key);
    });

    test('a silently dropped rewrap is detected by read-back', () async {
      final preferences = _RefusingPreferences(<String, Object>{});
      final store = storeFor(preferences);
      final key = (await store.setup(passphrase))!;

      preferences.dropWrites = true;

      expect(await store.rewrap('another passphrase', key), isFalse);
      expect(await store.unlock(passphrase), key);
    });

    test('setup never overwrites an existing envelope', () async {
      final preferences = await prefs();
      final store = storeFor(preferences);
      final key = (await store.setup(passphrase))!;
      final wrapped = preferences.getString(WebKeyStore.wrappedKey)!;

      final different = await store.setupResult('different horse battery');
      expect(different.key, isNull);
      expect(different.conflict, isTrue);
      expect(preferences.getString(WebKeyStore.wrappedKey), wrapped);

      final same = await store.setupResult(passphrase);
      expect(same.key, key);
      expect(same.conflict, isFalse);
      expect(await store.unlock(passphrase), key);
    });

    test(
      'the envelope reader detects per-thread and legacy envelopes',
      () async {
        final preferences = await prefs();
        final cipher = ConversationCipher(
          Uint8List.fromList(List<int>.generate(32, (i) => i + 1)),
        );
        final envelope = cipher.encrypt('{"id":"x"}');
        final reader = ConversationEnvelopeReader(preferences);

        expect(reader.hasEncryptedRecords(), isFalse);
        await preferences.setString(
          ConversationStore.conversationKey('x'),
          envelope,
        );
        expect(reader.hasEncryptedRecords(), isTrue);

        await preferences.remove(ConversationStore.conversationKey('x'));
        await preferences.setString(
          ConversationStore.conversationsKey,
          envelope,
        );
        expect(reader.hasEncryptedRecords(), isTrue);
      },
    );

    test('clear removes the envelope and reports refusal', () async {
      final preferences = await prefs();
      final store = storeFor(preferences);
      await store.setup(passphrase);

      expect(await store.clear(), isTrue);
      expect(store.isConfigured, isFalse);
      expect(await store.unlock(passphrase), isNull);

      final refusing = _RefusingPreferences(<String, Object>{
        WebKeyStore.wrappedKey: 'envelope',
      }, failWrites: true);
      expect(await storeFor(refusing).clear(), isFalse);
    });
  });
}

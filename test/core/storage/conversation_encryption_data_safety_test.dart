import 'dart:convert';
import 'dart:typed_data';

import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/core/data/crypto/conversation_cipher.dart';
import 'package:chat_ai_app/features/chat/domain/ports/conversation_store.dart';
import 'package:chat_ai_app/features/chat/data/datasources/prefs_conversation_store.dart';
import 'package:chat_ai_app/features/chat/data/mappers/conversation_hydration.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Uint8List key([int seed = 0]) => Uint8List.fromList(<int>[
    for (var i = 0; i < 32; i++) (i * 7 + seed) & 0xff,
  ]);

  Conversation thread(String id, {int updatedAtMs = 1, String? text}) {
    return Conversation(
      id: id,
      messages:
          text == null
              ? const <Message>[]
              : <Message>[Message(text: text, role: MessageRole.user)],
      updatedAtMs: updatedAtMs,
    );
  }

  String recordKey(String id) => ConversationStore.conversationKey(id);

  /// A per-thread record that is structurally envelope-like but carries a
  /// conversation body, so treating it as legacy plaintext would expose it.
  String envelopeLike(Map<String, Object?> markers) {
    final body =
        jsonDecode(
              thread('a', updatedAtMs: 5, text: 'SHOULD-NOT-DECODE').encode(),
            )
            as Map<String, Object?>;
    return jsonEncode(<String, Object?>{...body, ...markers});
  }

  List<String> recordKeys(SharedPreferences prefs) => <String>[
    for (final key in prefs.getKeys())
      if (key.startsWith(ConversationStore.conversationKeyPrefix)) key,
  ]..sort();

  group('wrong-key envelopes and readable legacy copies', () {
    test(
      'keeps the envelope and the legacy blob when the key cannot open it',
      () async {
        final legacy = thread('a', updatedAtMs: 1, text: 'legacy-copy');
        final otherCipher = ConversationCipher(key(1));
        final wrongEnvelope = otherCipher.encrypt(
          thread('a', updatedAtMs: 9, text: 'locked-copy').encode(),
        );
        SharedPreferences.setMockInitialValues(<String, Object>{
          ConversationStore.conversationIdsKey: '["a"]',
          recordKey('a'): wrongEnvelope,
          ConversationStore.conversationsKey: Conversation.encodeAll(
            <Conversation>[legacy],
          ),
        });
        final prefs = await SharedPreferences.getInstance();
        final cipher = ConversationCipher(key());
        final store = PrefsConversationStore(prefs, cipher: cipher);

        final payload = store.readHydrationPayload();
        final hydrated = hydrateConversations(payload, key: key());
        expect(
          hydrated.conversations.single.messages.single.text,
          'legacy-copy',
          reason: 'a readable legacy copy must still be shown',
        );

        store.seedFromHydration(payload, (
          conversations: hydrated.conversations,
          activeId: hydrated.activeId,
        ));

        expect(await store.migrateToEncrypted(), isFalse);
        expect(
          prefs.getString(recordKey('a')),
          wrongEnvelope,
          reason: 'migration must not overwrite ciphertext another key owns',
        );

        final blob = prefs.getString(ConversationStore.conversationsKey);
        expect(blob, isNotNull, reason: 'the only readable copy must survive');
        expect(cipher.isEnvelopeLike(blob!), isTrue);
        expect(
          cipher.decryptRecord(blob),
          Conversation.encodeAll(<Conversation>[legacy]),
        );

        await store.saveAll(hydrated.conversations);
        expect(
          prefs.getString(ConversationStore.conversationsKey),
          isNotNull,
          reason: 'saveAll must never delete the legacy blob',
        );

        final rebooted = PrefsConversationStore(prefs, cipher: cipher);
        expect(
          rebooted.loadAll().single.messages.single.text,
          'legacy-copy',
          reason: 'the current key can still read its own copy after a save',
        );
      },
    );
  });

  group('saveAll legacy blob retention', () {
    test('never deletes a blob that holds an unrepresented thread', () async {
      final olderA = thread('a', updatedAtMs: 1, text: 'old-a');
      final newerA = thread('a', updatedAtMs: 2, text: 'new-a');
      final b = thread('b', updatedAtMs: 3, text: 'b');
      SharedPreferences.setMockInitialValues(<String, Object>{
        ConversationStore.conversationIdsKey: '["a"]',
        recordKey('a'): olderA.encode(),
        ConversationStore.conversationsKey: Conversation.encodeAll(
          <Conversation>[newerA, b],
        ),
      });
      final prefs = await SharedPreferences.getInstance();
      final store = PrefsConversationStore(prefs);
      final payload = store.readHydrationPayload();
      final snapshot = decodeHydrationPayload(payload);
      expect(
        snapshot.conversations.map((c) => c.id),
        containsAll(<String>['a', 'b']),
      );
      store.seedFromHydration(payload, snapshot);

      expect(await store.saveAll(snapshot.conversations), isTrue);

      expect(
        prefs.getString(ConversationStore.conversationsKey),
        isNotNull,
        reason: 'B exists only in the legacy blob',
      );

      final reloaded = PrefsConversationStore(prefs).loadAll();
      expect(
        reloaded.firstWhere((c) => c.id == 'a').messages.single.text,
        'new-a',
        reason: 'the newer legacy copy must win over the older thread record',
      );
      expect(reloaded.firstWhere((c) => c.id == 'b').messages.single.text, 'b');
    });
  });

  group('envelope-like records', () {
    final variants = <String, Map<String, Object?>>{
      'a flipped alg': <String, Object?>{
        'v': 2,
        'alg': 'A128GCM',
        'n': 'AAAAAAAAAAAAAAAA',
        'c': 'AAAA',
      },
      'a future version': <String, Object?>{
        'v': 3,
        'alg': 'A256GCM',
        'n': 'AAAAAAAAAAAAAAAA',
        'c': 'AAAA',
      },
      'missing nonce and ciphertext': <String, Object?>{
        'v': 2,
        'alg': 'A256GCM',
      },
    };

    for (final entry in variants.entries) {
      test('${entry.key} is preserved, never decoded or deleted', () async {
        final raw = envelopeLike(entry.value);
        SharedPreferences.setMockInitialValues(<String, Object>{
          ConversationStore.conversationIdsKey: '["a"]',
          recordKey('a'): raw,
        });
        final prefs = await SharedPreferences.getInstance();
        final store = PrefsConversationStore(
          prefs,
          cipher: ConversationCipher(key()),
        );

        expect(store.loadAll(), isEmpty);
        await pumpEventQueue();
        expect(prefs.getString(recordKey('a')), raw);

        await store.saveAll(const <Conversation>[]);
        expect(
          prefs.getString(recordKey('a')),
          raw,
          reason: 'stale cleanup must preserve envelope-like data',
        );

        final cleared = await store.clear();
        expect(cleared, isFalse);
        expect(
          prefs.getString(recordKey('a')),
          raw,
          reason: 'clear must preserve data it cannot prove is disposable',
        );
      });
    }
  });

  group('migration coverage', () {
    test('encrypts orphaned and corrupt per-thread records in place', () async {
      final a = thread('a', updatedAtMs: 3, text: 'a');
      final orphan = thread('other', updatedAtMs: 2, text: 'orphan');
      const corrupt = 'not-json';
      SharedPreferences.setMockInitialValues(<String, Object>{
        ConversationStore.conversationIdsKey: '["a"]',
        recordKey('a'): a.encode(),
        recordKey('orphan'): orphan.encode(),
        recordKey('bad'): corrupt,
      });
      final prefs = await SharedPreferences.getInstance();
      final cipher = ConversationCipher(key());
      final store = PrefsConversationStore(prefs, cipher: cipher);

      expect(await store.migrateToEncrypted(), isTrue);

      for (final id in <String>['a', 'orphan', 'bad']) {
        final raw = prefs.getString(recordKey(id))!;
        expect(cipher.isEnvelope(raw), isTrue, reason: '$id must be encrypted');
      }
      expect(
        cipher.decryptRecord(prefs.getString(recordKey('orphan'))!),
        orphan.encode(),
        reason: 'the original bytes must survive encryption',
      );
      expect(cipher.decryptRecord(prefs.getString(recordKey('bad'))!), corrupt);
    });

    test(
      'reports incomplete and preserves an unreadable envelope-like record',
      () async {
        final v3 = envelopeLike(<String, Object?>{
          'v': 3,
          'alg': 'A256GCM',
          'n': 'AAAAAAAAAAAAAAAA',
          'c': 'AAAA',
        });
        final b = thread('b', updatedAtMs: 2, text: 'b');
        SharedPreferences.setMockInitialValues(<String, Object>{
          ConversationStore.conversationIdsKey: '["a","b"]',
          recordKey('a'): v3,
          recordKey('b'): b.encode(),
        });
        final prefs = await SharedPreferences.getInstance();
        final cipher = ConversationCipher(key());
        final store = PrefsConversationStore(prefs, cipher: cipher);

        expect(await store.migrateToEncrypted(), isFalse);

        expect(prefs.getString(recordKey('a')), v3);
        expect(
          cipher.isEnvelope(prefs.getString(recordKey('b'))!),
          isTrue,
          reason: 'every readable plaintext record must still be encrypted',
        );
      },
    );

    test('decrypts an encrypted legacy blob in the fallback path', () async {
      final a = thread('a', updatedAtMs: 1, text: 'from-blob');
      final cipher = ConversationCipher(key());
      SharedPreferences.setMockInitialValues(<String, Object>{
        ConversationStore.conversationIdsKey: '["missing"]',
        ConversationStore.conversationsKey: cipher.encrypt(
          Conversation.encodeAll(<Conversation>[a]),
        ),
      });
      final prefs = await SharedPreferences.getInstance();

      final loaded = PrefsConversationStore(prefs, cipher: cipher).loadAll();

      expect(loaded.single.messages.single.text, 'from-blob');
    });

    test('merges an encrypted legacy blob with per-thread records', () async {
      final a = thread('a', updatedAtMs: 1, text: 'from-blob');
      final b = thread('b', updatedAtMs: 2, text: 'from-record');
      final cipher = ConversationCipher(key());
      SharedPreferences.setMockInitialValues(<String, Object>{
        ConversationStore.conversationsKey: cipher.encrypt(
          Conversation.encodeAll(<Conversation>[a]),
        ),
        recordKey('b'): b.encode(),
      });
      final prefs = await SharedPreferences.getInstance();

      final loaded = PrefsConversationStore(prefs, cipher: cipher).loadAll();

      expect(loaded.map((c) => c.id), <String>['b', 'a']);
      expect(loaded.map((c) => c.messages.single.text), <String>[
        'from-record',
        'from-blob',
      ]);
    });

    test('keeps and encrypts a non-empty corrupt legacy blob', () async {
      final prefs = _FailingWritePreferences(<String, Object>{
        ConversationStore.conversationsKey: 'not-json',
      });
      final cipher = ConversationCipher(key());
      final store = PrefsConversationStore(prefs, cipher: cipher);

      expect(await store.migrateToEncrypted(), isFalse);

      final blob = prefs.getString(ConversationStore.conversationsKey)!;
      expect(cipher.isEnvelope(blob), isTrue);
      expect(cipher.decryptRecord(blob), 'not-json');
    });

    test(
      'encrypts an unrepresentable legacy blob in place and keeps it',
      () async {
        final a = thread('a', updatedAtMs: 1, text: 'a');
        final b = thread('b', updatedAtMs: 2, text: 'b');
        final legacy = Conversation.encodeAll(<Conversation>[a, b]);
        final prefs = _FailingWritePreferences(<String, Object>{
          ConversationStore.conversationsKey: legacy,
        })..failSetStringKeys.add(recordKey('b'));
        final cipher = ConversationCipher(key());
        final store = PrefsConversationStore(prefs, cipher: cipher);

        expect(await store.migrateToEncrypted(), isFalse);

        final blob = prefs.getString(ConversationStore.conversationsKey);
        expect(blob, isNotNull);
        expect(cipher.isEnvelope(blob!), isTrue);
        expect(cipher.decryptRecord(blob), legacy);

        prefs.failSetStringKeys.clear();
        expect(await store.migrateToEncrypted(), isTrue);
        expect(prefs.getString(ConversationStore.conversationsKey), isNull);
      },
    );
  });

  group('all-record migration', () {
    test('leaves no plaintext per-thread record behind', () async {
      final conversations = <Conversation>[
        thread('a', updatedAtMs: 3, text: 'a'),
        thread('b', updatedAtMs: 2, text: 'b'),
      ];
      SharedPreferences.setMockInitialValues(<String, Object>{
        ConversationStore.conversationIdsKey: '["a"]',
        recordKey('a'): conversations[0].encode(),
        recordKey('b'): conversations[1].encode(),
        recordKey('id-mismatch'): thread('other', updatedAtMs: 1).encode(),
      });
      final prefs = await SharedPreferences.getInstance();
      final cipher = ConversationCipher(key());
      final store = PrefsConversationStore(prefs, cipher: cipher);

      expect(await store.migrateToEncrypted(), isTrue);

      for (final key in recordKeys(prefs)) {
        final raw = prefs.getString(key)!;
        expect(cipher.isEnvelope(raw), isTrue, reason: '$key stayed plaintext');
      }
    });
  });
}

/// A [SharedPreferences] fake whose selected string writes are refused.
class _FailingWritePreferences implements SharedPreferences {
  _FailingWritePreferences(this.values);

  final Map<String, Object> values;
  final Set<String> failSetStringKeys = <String>{};

  @override
  String? getString(String key) => values[key] as String?;

  @override
  Set<String> getKeys() => Set<String>.from(values.keys);

  @override
  bool containsKey(String key) => values.containsKey(key);

  @override
  Future<bool> setString(String key, String value) async {
    if (failSetStringKeys.contains(key)) return false;
    values[key] = value;
    return true;
  }

  @override
  Future<bool> remove(String key) async {
    values.remove(key);
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

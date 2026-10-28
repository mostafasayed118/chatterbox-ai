import 'dart:convert';

import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/features/chat/domain/ports/conversation_store.dart';
import 'package:chat_ai_app/features/chat/data/datasources/prefs_conversation_store.dart';
import 'package:chat_ai_app/features/chat/data/mappers/conversation_hydration.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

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

  String key(String id) => ConversationStore.conversationKey(id);

  Future<(SharedPreferences, PrefsConversationStore)> storeWith(
    Map<String, Object> initial,
  ) async {
    SharedPreferences.setMockInitialValues(initial);
    final prefs = await SharedPreferences.getInstance();
    return (prefs, PrefsConversationStore(prefs));
  }

  List<String> storedIds(SharedPreferences prefs) {
    final raw = prefs.getString(ConversationStore.conversationIdsKey);
    if (raw == null) return const <String>[];
    return <String>[
      for (final id in jsonDecode(raw) as List<Object?>)
        if (id is String) id,
    ];
  }

  Iterable<String> perThreadKeys(SharedPreferences prefs) => prefs
      .getKeys()
      .where((k) => k.startsWith(ConversationStore.conversationKeyPrefix));

  group('Conversation single-record codec', () {
    test('round-trips through encode/decode', () {
      final original = thread('a', updatedAtMs: 42, text: 'hello');
      final restored = Conversation.decode(original.encode());

      expect(restored, isNotNull);
      expect(restored!.id, 'a');
      expect(restored.updatedAtMs, 42);
      expect(restored.messages.single.text, 'hello');
    });

    test('returns null for corrupt payloads', () {
      expect(Conversation.decode('not-json'), isNull);
      expect(Conversation.decode('{"messages":[]}'), isNull);
      expect(Conversation.decode('[]'), isNull);
    });
  });

  group('PrefsConversationStore per-thread keys', () {
    test('saves one key per thread plus the newest-first index', () async {
      final (prefs, store) = await storeWith(<String, Object>{});

      await store.saveAll(<Conversation>[
        thread('old', updatedAtMs: 1, text: 'first'),
        thread('new', updatedAtMs: 2, text: 'second'),
      ]);
      await store.saveActiveId('new');

      expect(
        prefs.getString(key('old')),
        thread('old', updatedAtMs: 1, text: 'first').encode(),
      );
      expect(
        prefs.getString(key('new')),
        thread('new', updatedAtMs: 2, text: 'second').encode(),
      );
      expect(prefs.getString(ConversationStore.conversationsKey), isNull);
      expect(storedIds(prefs), <String>['new', 'old']);

      final reloaded = PrefsConversationStore(prefs);
      expect(reloaded.loadAll().map((c) => c.id), <String>['new', 'old']);
      expect(reloaded.loadAll().first.messages.single.text, 'second');
      expect(reloaded.loadActiveId(), 'new');
    });

    test('an unsorted caller still yields a newest-first index', () async {
      final (prefs, store) = await storeWith(<String, Object>{});

      await store.saveAll(<Conversation>[
        thread('middle', updatedAtMs: 2),
        thread('newest', updatedAtMs: 3),
        thread('oldest', updatedAtMs: 1),
      ]);

      expect(storedIds(prefs), <String>['newest', 'middle', 'oldest']);
      expect(store.loadAll().map((c) => c.id), <String>[
        'newest',
        'middle',
        'oldest',
      ]);
    });

    test('migrates the legacy array and drops corrupt records', () async {
      final good = thread('good', updatedAtMs: 2, text: 'kept');
      final older = thread('older', updatedAtMs: 1);
      final legacy =
          '[${good.encode()},${older.encode()},'
          '{"messages":[]},"nonsense"]';
      final (prefs, store) = await storeWith(<String, Object>{
        ConversationStore.conversationsKey: legacy,
      });

      expect(store.loadAll().map((c) => c.id), <String>['good', 'older']);

      // Migration is atomic: the legacy key only disappears once every record
      // and the index are on disk.
      await pumpEventQueue();
      expect(prefs.getString(ConversationStore.conversationsKey), isNull);
      expect(prefs.getString(key('good')), good.encode());
      expect(storedIds(prefs), <String>['good', 'older']);

      final reopened = PrefsConversationStore(prefs);
      expect(reopened.loadAll().map((c) => c.id), <String>['good', 'older']);
      expect(reopened.loadAll().first.messages.single.text, 'kept');
    });

    test('migration seeds fingerprints so a re-save is a no-op', () async {
      final good = thread('good', updatedAtMs: 2, text: 'kept');
      final (prefs, store) = await storeWith(<String, Object>{
        ConversationStore.conversationsKey: Conversation.encodeAll(
          <Conversation>[good],
        ),
      });
      expect(store.loadAll(), hasLength(1));
      await pumpEventQueue();

      final sentinel =
          thread('good', updatedAtMs: 99, text: 'external').encode();
      await prefs.setString(key('good'), sentinel);

      await store.saveAll(<Conversation>[good]);
      expect(
        prefs.getString(key('good')),
        sentinel,
        reason:
            'the migrated timestamp must let an unchanged record skip encode',
      );
    });

    test('skips missing and corrupt per-thread records', () async {
      final (_, store) = await storeWith(<String, Object>{
        ConversationStore.conversationIdsKey: '["good","corrupt","missing"]',
        key('good'): thread('good', updatedAtMs: 5).encode(),
        key('corrupt'): 'not-json',
      });

      expect(store.loadAll().map((c) => c.id), <String>['good']);
    });

    test('deletes the key of a thread removed from the list', () async {
      final (prefs, store) = await storeWith(<String, Object>{});
      await store.saveAll(<Conversation>[
        thread('a', updatedAtMs: 2),
        thread('b', updatedAtMs: 1),
      ]);

      await store.saveAll(<Conversation>[thread('a', updatedAtMs: 2)]);

      expect(prefs.getString(key('b')), isNull);
      expect(prefs.getString(key('a')), isNotNull);
      expect(storedIds(prefs), <String>['a']);
      expect(store.loadAll().map((c) => c.id), <String>['a']);
    });

    test('rewrites only records whose JSON changed', () async {
      final (prefs, store) = await storeWith(<String, Object>{});
      final original = thread('a', updatedAtMs: 1, text: 'one');
      await store.saveAll(<Conversation>[original]);

      // Prove an unchanged save does not touch the key: overwrite it behind
      // the store's back and check the external value survives.
      final sentinel = thread('a', updatedAtMs: 99, text: 'external').encode();
      await prefs.setString(key('a'), sentinel);

      await store.saveAll(<Conversation>[original]);
      expect(
        prefs.getString(key('a')),
        sentinel,
        reason: 'an unchanged record must not be rewritten',
      );

      final changed = original.copyWith(updatedAtMs: 7);
      await store.saveAll(<Conversation>[changed]);
      expect(prefs.getString(key('a')), changed.encode());
    });

    test('seeded caches skip unchanged records on the first save', () async {
      final prefs = _FailingPreferences();
      prefs.values
        ..[ConversationStore.conversationIdsKey] = '["b","a"]'
        ..[key('a')] = thread('a', updatedAtMs: 1).encode()
        ..[key('b')] = thread('b', updatedAtMs: 2).encode();
      final store = PrefsConversationStore(prefs);
      final payload = store.readHydrationPayload();
      final snapshot = decodeHydrationPayload(payload);
      store.seedFromHydration(payload, snapshot);

      prefs.setStringKeys.clear();
      await store.saveAll(snapshot.conversations);
      expect(prefs.setStringKeys, isEmpty, reason: 'nothing changed');

      final changed = <Conversation>[
        for (final conversation in snapshot.conversations)
          conversation.id == 'b'
              ? conversation.copyWith(updatedAtMs: 3)
              : conversation,
      ];
      await store.saveAll(changed);
      expect(prefs.setStringKeys, <String>[key('b')]);
    });

    test('an empty save removes every record and clears the index', () async {
      final (prefs, store) = await storeWith(<String, Object>{});
      await store.saveAll(<Conversation>[
        thread('a', updatedAtMs: 2),
        thread('b', updatedAtMs: 1),
      ]);

      await store.saveAll(const <Conversation>[]);

      expect(perThreadKeys(prefs), isEmpty);
      expect(storedIds(prefs), isEmpty);
      expect(store.loadAll(), isEmpty);
    });

    test('clear removes every stored key and resets the caches', () async {
      final (prefs, store) = await storeWith(<String, Object>{
        ConversationStore.conversationsKey: Conversation.encodeAll(
          <Conversation>[thread('legacy', updatedAtMs: 1)],
        ),
      });
      expect(store.loadAll(), hasLength(1));
      await pumpEventQueue();

      await store.saveAll(<Conversation>[
        thread('a', updatedAtMs: 2),
        thread('b', updatedAtMs: 1),
      ]);
      await store.saveActiveId('a');

      await store.clear();

      expect(
        prefs.getKeys().where(
          (k) => k.startsWith(ConversationStore.conversationKeyPrefix),
        ),
        isEmpty,
        reason: 'no chat key may survive a clear',
      );
      expect(store.loadAll(), isEmpty);
      expect(store.loadActiveId(), isNull);

      // The store is reusable after a clear.
      await store.saveAll(<Conversation>[thread('a', updatedAtMs: 3)]);
      expect(store.loadAll().map((c) => c.id), <String>['a']);
    });
  });

  group('PrefsConversationStore index recovery', () {
    test('recovers per-thread records when the index is corrupt', () async {
      final (prefs, store) = await storeWith(<String, Object>{
        ConversationStore.conversationIdsKey: 'not-json',
        key('older'): thread('older', updatedAtMs: 1, text: 'one').encode(),
        key('newer'): thread('newer', updatedAtMs: 2, text: 'two').encode(),
      });

      expect(store.loadAll().map((c) => c.id), <String>['newer', 'older']);

      await pumpEventQueue();
      expect(storedIds(prefs), <String>['newer', 'older']);

      final reopened = PrefsConversationStore(prefs);
      expect(reopened.loadAll().map((c) => c.id), <String>['newer', 'older']);
      expect(reopened.loadAll().first.messages.single.text, 'two');
    });

    test('recovers per-thread records when the index is missing', () async {
      final (prefs, store) = await storeWith(<String, Object>{
        key('only'): thread('only', updatedAtMs: 3, text: 'kept').encode(),
      });

      expect(store.loadAll().map((c) => c.id), <String>['only']);

      await pumpEventQueue();
      expect(storedIds(prefs), <String>['only']);
    });

    test('an incomplete index does not hide a valid record', () async {
      final (prefs, store) = await storeWith(<String, Object>{
        ConversationStore.conversationIdsKey: '["a"]',
        key('a'): thread('a', updatedAtMs: 1, text: 'indexed').encode(),
        key('b'): thread('b', updatedAtMs: 2, text: 'unindexed').encode(),
      });

      expect(store.loadAll().map((c) => c.id), <String>['b', 'a']);

      await pumpEventQueue();
      expect(storedIds(prefs), <String>[
        'b',
        'a',
      ], reason: 'a record missing from the index must be re-indexed');
      expect(prefs.getString(key('b')), isNotNull);

      final reopened = PrefsConversationStore(prefs);
      expect(reopened.loadAll().map((c) => c.id), <String>['b', 'a']);
      expect(reopened.loadAll().first.messages.single.text, 'unindexed');
    });

    test('drops an indexed record that names a different id', () async {
      final (prefs, store) = await storeWith(<String, Object>{
        ConversationStore.conversationIdsKey: '["a"]',
        key('a'): thread('other', updatedAtMs: 1).encode(),
      });

      expect(store.loadAll(), isEmpty);

      await pumpEventQueue();
      expect(
        prefs.getString(key('a')),
        isNull,
        reason: 'a payload id that disagrees with its key is not trustworthy',
      );
      expect(storedIds(prefs), isEmpty);
    });

    test('drops keys that do not decode during recovery', () async {
      final (prefs, store) = await storeWith(<String, Object>{
        ConversationStore.conversationIdsKey: '[]',
        key('good'): thread('good', updatedAtMs: 1).encode(),
        key('broken'): 'not-json',
        key('mismatched'): thread('other', updatedAtMs: 2).encode(),
      });

      expect(store.loadAll().map((c) => c.id), <String>['good']);

      await pumpEventQueue();
      expect(prefs.getString(key('broken')), isNull);
      expect(
        prefs.getString(key('mismatched')),
        isNull,
        reason: 'a payload id that disagrees with its key is not trustworthy',
      );
      expect(storedIds(prefs), <String>['good']);
    });

    test(
      'legacy migration merges newer records when the index is corrupt',
      () async {
        final legacy = thread('legacy', updatedAtMs: 1, text: 'old');
        final (prefs, store) = await storeWith(<String, Object>{
          ConversationStore.conversationsKey: Conversation.encodeAll(
            <Conversation>[legacy],
          ),
          ConversationStore.conversationIdsKey: 'corrupt',
          key('orphan'): thread('orphan', updatedAtMs: 5).encode(),
        });

        expect(store.loadAll().map((c) => c.id), <String>['orphan', 'legacy']);

        await pumpEventQueue();
        expect(prefs.getString(ConversationStore.conversationsKey), isNull);
        expect(storedIds(prefs), <String>['orphan', 'legacy']);
      },
    );
  });

  group('Hydration payload', () {
    test('reads every raw chat key without decoding', () async {
      final good = thread('good', updatedAtMs: 2, text: 'kept');
      final (_, store) = await storeWith(<String, Object>{
        ConversationStore.conversationIdsKey: '["good"]',
        key('good'): good.encode(),
        ConversationStore.conversationsKey: 'legacy-json',
        ConversationStore.activeIdKey: 'good',
      });

      final payload = store.readHydrationPayload();

      expect(payload.index, '["good"]');
      expect(payload.records, <String, String>{'good': good.encode()});
      expect(payload.legacy, 'legacy-json');
      expect(payload.activeId, 'good');
    });

    test('decodes to the same order as loadAll for the indexed path', () async {
      final (_, store) = await storeWith(<String, Object>{});
      await store.saveAll(<Conversation>[
        thread('old', updatedAtMs: 1, text: 'first'),
        thread('new', updatedAtMs: 2, text: 'second'),
      ]);
      await store.saveActiveId('old');

      final decoded = decodeHydrationPayload(store.readHydrationPayload());

      expect(decoded.conversations.map((c) => c.id), <String>['new', 'old']);
      expect(decoded.conversations.first.messages.single.text, 'second');
      expect(decoded.activeId, 'old');
      expect(
        decoded.conversations.map((c) => c.id),
        store.loadAll().map((c) => c.id),
      );
    });

    test(
      'neither loadAll nor the snapshot decode truncates the history',
      () async {
        final legacy = Conversation.encodeAll(<Conversation>[
          for (var i = 0; i < 150; i++) thread('c$i', updatedAtMs: i + 1),
        ]);
        final (_, store) = await storeWith(<String, Object>{
          ConversationStore.conversationsKey: legacy,
        });

        expect(store.loadAll(), hasLength(150));
        await pumpEventQueue();

        final decoded = decodeHydrationPayload(store.readHydrationPayload());
        expect(decoded.conversations, hasLength(150));
        expect(decoded.conversations.first.id, 'c149');
        expect(decoded.conversations.last.id, 'c0');
      },
    );
  });

  group('deletion durability', () {
    test(
      'a deleted thread cannot reappear when its key removal fails',
      () async {
        final prefs = _RemoveFailingPreferences();
        final gone = thread('gone', updatedAtMs: 2, text: 'deleted');
        final keep = thread('keep', updatedAtMs: 1, text: 'kept');
        prefs.values
          ..[ConversationStore.conversationIdsKey] = '["gone","keep"]'
          ..[ConversationStore.activeIdKey] = 'gone'
          ..[key('gone')] = gone.encode()
          ..[key('keep')] = keep.encode();
        prefs.failRemoveKeys.add(key('gone'));

        final store = PrefsConversationStore(prefs);
        expect(store.loadAll().map((c) => c.id), <String>['gone', 'keep']);

        await store.saveAll(<Conversation>[keep]);

        // Restart: a fresh store over the same preferences.
        final restarted = PrefsConversationStore(prefs);
        expect(restarted.loadAll().map((c) => c.id), <String>[
          'keep',
        ], reason: 'a thread the user deleted must not be resurrected');
        expect(
          restarted.readHydrationPayload().records.keys,
          isNot(contains('gone')),
          reason: 'hydration must skip a tombstoned record',
        );
      },
    );

    test(
      'a tombstoned chat is hidden from the hydrated snapshot too',
      () async {
        final gone = thread('gone', updatedAtMs: 2, text: 'deleted');
        final keep = thread('keep', updatedAtMs: 1, text: 'kept');
        final prefs = _RemoveFailingPreferences();
        prefs.values
          ..[ConversationStore.deletedConversationIdsKey] = '["gone"]'
          ..[ConversationStore.conversationsKey] = Conversation.encodeAll(
            <Conversation>[gone, keep],
          )
          ..[key('keep')] = keep.encode();

        final store = PrefsConversationStore(prefs);

        expect(store.loadAll().map((c) => c.id), <String>['keep']);
        expect(
          decodeHydrationPayload(
            store.readHydrationPayload(),
          ).conversations.map((c) => c.id),
          <String>['keep'],
          reason: 'the boot snapshot must apply the same tombstones as loadAll',
        );
      },
    );

    test('clear-all tombstones a record whose key removal fails', () async {
      final prefs = _RemoveFailingPreferences();
      final legacy = Conversation.encodeAll(<Conversation>[
        thread('a', updatedAtMs: 2, text: 'one'),
      ]);
      prefs.values
        ..[ConversationStore.conversationIdsKey] = '["a","b"]'
        ..[ConversationStore.activeIdKey] = 'a'
        ..[ConversationStore.conversationsKey] = legacy
        ..[key('a')] = thread('a', updatedAtMs: 2, text: 'one').encode()
        ..[key('b')] = thread('b', updatedAtMs: 1, text: 'two').encode();
      prefs.failRemoveKeys.add(key('a'));

      final store = PrefsConversationStore(prefs);
      await store.clear();

      final restarted = PrefsConversationStore(prefs);
      expect(
        restarted.loadAll(),
        isEmpty,
        reason: 'delete-all must not resurrect a record it could not remove',
      );
      expect(
        restarted.readHydrationPayload().records,
        isEmpty,
        reason: 'hydration must skip the tombstoned record',
      );
    });

    test('a throwing removal still tombstones the deleted thread', () async {
      final prefs = _RemoveFailingPreferences();
      final gone = thread('gone', updatedAtMs: 2, text: 'deleted');
      final keep = thread('keep', updatedAtMs: 1, text: 'kept');
      prefs.values
        ..[ConversationStore.conversationIdsKey] = '["gone","keep"]'
        ..[ConversationStore.activeIdKey] = 'gone'
        ..[key('gone')] = gone.encode()
        ..[key('keep')] = keep.encode();
      prefs.throwRemoveKeys.add(key('gone'));

      final store = PrefsConversationStore(prefs);
      expect(store.loadAll().map((c) => c.id), <String>['gone', 'keep']);

      final bool saved = await store.saveAll(<Conversation>[keep]);

      expect(saved, isFalse);
      final restarted = PrefsConversationStore(prefs);
      expect(restarted.loadAll().map((c) => c.id), <String>[
        'keep',
      ], reason: 'a throwing removal must tombstone the deleted thread');
      expect(
        restarted.readHydrationPayload().records.keys,
        isNot(contains('gone')),
      );
    });

    test('clear-all tombstones a record whose removal throws', () async {
      final prefs = _RemoveFailingPreferences();
      final legacy = Conversation.encodeAll(<Conversation>[
        thread('a', updatedAtMs: 2, text: 'one'),
      ]);
      prefs.values
        ..[ConversationStore.conversationIdsKey] = '["a","b"]'
        ..[ConversationStore.activeIdKey] = 'a'
        ..[ConversationStore.conversationsKey] = legacy
        ..[key('a')] = thread('a', updatedAtMs: 2, text: 'one').encode()
        ..[key('b')] = thread('b', updatedAtMs: 1, text: 'two').encode();
      prefs.throwRemoveKeys.add(key('a'));

      final store = PrefsConversationStore(prefs);
      final bool cleared = await store.clear();

      expect(cleared, isFalse);
      final restarted = PrefsConversationStore(prefs);
      expect(
        restarted.loadAll(),
        isEmpty,
        reason: 'delete-all must not resurrect a record it could not remove',
      );
      expect(restarted.readHydrationPayload().records, isEmpty);
    });

    test(
      'a successful removal prunes the tombstone and new ids still save',
      () async {
        final prefs = _RemoveFailingPreferences();
        final gone = thread('gone', updatedAtMs: 2, text: 'deleted');
        final keep = thread('keep', updatedAtMs: 1, text: 'kept');
        prefs.values
          ..[ConversationStore.conversationIdsKey] = '["gone","keep"]'
          ..[key('gone')] = gone.encode()
          ..[key('keep')] = keep.encode();
        prefs.failRemoveKeys.add(key('gone'));
        final first = PrefsConversationStore(prefs);
        first.loadAll();
        await first.saveAll(<Conversation>[keep]);

        final store = PrefsConversationStore(prefs);
        store.loadAll();
        expect(
          prefs.getString(ConversationStore.deletedConversationIdsKey),
          isNotNull,
          reason: 'the failed removal must stay tombstoned across a restart',
        );
        prefs.failRemoveKeys.clear();
        final fresh = thread('fresh', updatedAtMs: 3, text: 'new');
        final saved = await store.saveAll(<Conversation>[fresh, keep]);

        final reloaded = PrefsConversationStore(prefs);
        expect(reloaded.loadAll().map((c) => c.id), <String>[
          'fresh',
          'keep',
        ], reason: 'the tombstone must not block ids that are not deleted');
        expect(prefs.getString(key('gone')), isNull);
        expect(
          prefs.getString(ConversationStore.deletedConversationIdsKey),
          isNull,
          reason: 'a successful removal prunes its tombstone',
        );
        expect(saved, isTrue);
      },
    );
  });

  group('durable write reporting', () {
    test('saveAll reports a failed record write', () async {
      final prefs = _FailingPreferences();
      final store = PrefsConversationStore(prefs);
      prefs.succeed = false;

      expect(await store.saveAll(<Conversation>[thread('a')]), isFalse);

      prefs.succeed = true;
      expect(await store.saveAll(<Conversation>[thread('a')]), isTrue);
    });

    test('saveActiveId reports a failed write', () async {
      final prefs = _FailingPreferences();
      final store = PrefsConversationStore(prefs);

      prefs.succeed = false;
      expect(await store.saveActiveId('a'), isFalse);

      prefs.succeed = true;
      expect(await store.saveActiveId('a'), isTrue);
    });

    test('clear reports a failed removal', () async {
      final prefs = _FailingPreferences();
      final store = PrefsConversationStore(prefs);
      await store.saveAll(<Conversation>[thread('a')]);

      prefs.succeed = false;
      expect(await store.clear(), isFalse);

      prefs.succeed = true;
      expect(await store.clear(), isTrue);
    });
  });

  group('PrefsConversationStore active id writes', () {
    test('a failed write leaves the cache unchanged so it retries', () async {
      final prefs = _FailingPreferences();
      final store = PrefsConversationStore(prefs);

      prefs.succeed = false;
      await store.saveActiveId('a');
      expect(prefs.values.containsKey(ConversationStore.activeIdKey), isFalse);

      prefs.succeed = true;
      await store.saveActiveId('a');

      expect(prefs.values[ConversationStore.activeIdKey], 'a');
      expect(
        prefs.setStringCalls,
        2,
        reason: 'the failed save must not be cached as written',
      );
    });

    test('a failed remove retries instead of caching null', () async {
      final prefs = _FailingPreferences();
      final store = PrefsConversationStore(prefs);
      await store.saveActiveId('a');

      prefs.succeed = false;
      await store.saveActiveId(null);
      expect(prefs.values[ConversationStore.activeIdKey], 'a');

      prefs.succeed = true;
      await store.saveActiveId(null);
      expect(prefs.values.containsKey(ConversationStore.activeIdKey), isFalse);
    });
  });
}

/// A [SharedPreferences] fake whose writes can be made to fail.
class _FailingPreferences implements SharedPreferences {
  final Map<String, Object> values = <String, Object>{};
  bool succeed = true;
  int setStringCalls = 0;
  final List<String> setStringKeys = <String>[];

  @override
  String? getString(String key) => values[key] as String?;

  @override
  Set<String> getKeys() => Set<String>.from(values.keys);

  @override
  bool containsKey(String key) => values.containsKey(key);

  @override
  Future<bool> setString(String key, String value) async {
    setStringCalls++;
    setStringKeys.add(key);
    if (!succeed) return false;
    values[key] = value;
    return true;
  }

  @override
  Future<bool> remove(String key) async {
    if (!succeed) return false;
    values.remove(key);
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A [SharedPreferences] fake whose removals fail for selected keys.
class _RemoveFailingPreferences implements SharedPreferences {
  final Map<String, Object> values = <String, Object>{};
  final Set<String> failRemoveKeys = <String>{};
  final Set<String> throwRemoveKeys = <String>{};

  @override
  String? getString(String key) => values[key] as String?;

  @override
  Set<String> getKeys() => Set<String>.from(values.keys);

  @override
  bool containsKey(String key) => values.containsKey(key);

  @override
  Future<bool> setString(String key, String value) async {
    values[key] = value;
    return true;
  }

  @override
  Future<bool> remove(String key) async {
    if (throwRemoveKeys.contains(key)) {
      throw StateError('remove unavailable');
    }
    if (failRemoveKeys.contains(key)) return false;
    values.remove(key);
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

import 'dart:convert';

import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/features/chat/domain/ports/conversation_store.dart';
import 'package:chat_ai_app/features/chat/data/datasources/prefs_conversation_store.dart';
import 'package:chat_ai_app/features/chat/data/mappers/conversation_hydration.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversation_providers.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/chat_provider.dart';
import 'package:chat_ai_app/features/chat/domain/services/conversation_service.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/initial_chat_snapshot.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../helpers/chat_container.dart';
import '../../../../helpers/fake_ai_gateway.dart';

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

  Map<String, String> recordsOf(List<Conversation> conversations) {
    return <String, String>{
      for (final conversation in conversations)
        conversation.id: conversation.encode(),
    };
  }

  group('decodeHydrationPayload', () {
    test(
      'decodes indexed threads newest-first and keeps a valid active id',
      () {
        final old = thread('old', updatedAtMs: 1, text: 'first');
        final new_ = thread('new', updatedAtMs: 2, text: 'second');

        final decoded = decodeHydrationPayload((
          index: '["old","new"]',
          records: recordsOf(<Conversation>[old, new_]),
          legacy: null,
          activeId: 'old',
          tombstones: const <String>{},
        ));

        expect(decoded.conversations.map((c) => c.id), <String>['new', 'old']);
        expect(decoded.conversations.first.messages.single.text, 'second');
        expect(decoded.activeId, 'old');
      },
    );

    test('falls back to the legacy array when there is no index', () {
      final legacy = Conversation.encodeAll(<Conversation>[
        thread('older', updatedAtMs: 1),
        thread('newer', updatedAtMs: 2),
      ]);

      final decoded = decodeHydrationPayload((
        index: null,
        records: const <String, String>{},
        legacy: legacy,
        activeId: 'missing',
        tombstones: const <String>{},
      ));

      expect(decoded.conversations.map((c) => c.id), <String>[
        'newer',
        'older',
      ]);
      expect(decoded.activeId, 'newer');
    });

    test('merges newer per-thread records with the legacy array', () {
      final legacy = Conversation.encodeAll(<Conversation>[
        thread('same', updatedAtMs: 1, text: 'old'),
      ]);
      final newer = thread('same', updatedAtMs: 5, text: 'new');
      final recordOnly = thread('record-only', updatedAtMs: 3);

      final decoded = decodeHydrationPayload((
        index: null,
        records: recordsOf(<Conversation>[newer, recordOnly]),
        legacy: legacy,
        activeId: 'same',
        tombstones: const <String>{},
      ));

      expect(decoded.conversations.map((c) => c.id), <String>[
        'same',
        'record-only',
      ]);
      expect(decoded.conversations.first.messages.single.text, 'new');
    });

    test('a tombstoned thread is filtered from the legacy fallback', () {
      final gone = thread('gone', updatedAtMs: 2);
      final keep = thread('keep', updatedAtMs: 1);
      final decoded = decodeHydrationPayload((
        index: '[]',
        records: const <String, String>{},
        legacy: Conversation.encodeAll(<Conversation>[gone, keep]),
        activeId: 'gone',
        tombstones: const <String>{'gone'},
      ));

      expect(decoded.conversations.map((c) => c.id), <String>['keep']);
      expect(decoded.activeId, 'keep');
    });

    test('a tombstoned thread is filtered from the legacy merge', () {
      final gone = thread('gone', updatedAtMs: 2, text: 'deleted');
      final keep = thread('keep', updatedAtMs: 1);
      final decoded = decodeHydrationPayload((
        index: null,
        records: recordsOf(<Conversation>[keep]),
        legacy: Conversation.encodeAll(<Conversation>[gone, keep]),
        activeId: 'gone',
        tombstones: const <String>{'gone'},
      ));

      expect(decoded.conversations.map((c) => c.id), <String>['keep']);
      expect(decoded.activeId, 'keep');
    });

    test('skips corrupt records and keeps the rest', () {
      final good = thread('good', updatedAtMs: 2, text: 'kept');

      final decoded = decodeHydrationPayload((
        index: '["good","broken"]',
        records: <String, String>{'good': good.encode(), 'broken': 'not-json'},
        legacy: null,
        activeId: 'broken',
        tombstones: const <String>{},
      ));

      expect(decoded.conversations.map((c) => c.id), <String>['good']);
      expect(decoded.activeId, 'good');
    });

    test('keeps every thread instead of truncating to 100', () {
      final conversations = <Conversation>[
        for (var i = 0; i < 150; i++) thread('c$i', updatedAtMs: i + 1),
      ];

      final decoded = decodeHydrationPayload((
        index: jsonEncode(<String>[for (var i = 0; i < 150; i++) 'c$i']),
        records: recordsOf(conversations),
        legacy: null,
        activeId: null,
        tombstones: const <String>{},
      ));

      expect(decoded.conversations, hasLength(150));
      expect(decoded.conversations.first.id, 'c149');
      expect(decoded.conversations.last.id, 'c0');
    });

    test('a partial index still surfaces the unindexed record', () {
      final indexed = thread('indexed', updatedAtMs: 1);
      final unindexed = thread('unindexed', updatedAtMs: 2);

      final decoded = decodeHydrationPayload((
        index: '["indexed"]',
        records: recordsOf(<Conversation>[indexed, unindexed]),
        legacy: null,
        activeId: 'unindexed',
        tombstones: const <String>{},
      ));

      expect(decoded.conversations.map((c) => c.id), <String>[
        'unindexed',
        'indexed',
      ]);
      expect(decoded.activeId, 'unindexed');
    });

    test('an invalid active id falls back to the newest thread', () {
      final decoded = decodeHydrationPayload((
        index: '["a"]',
        records: recordsOf(<Conversation>[thread('a', updatedAtMs: 3)]),
        legacy: null,
        activeId: 'gone',
        tombstones: const <String>{},
      ));

      expect(decoded.activeId, 'a');
    });

    test('an empty payload yields no conversations and no active id', () {
      final decoded = decodeHydrationPayload((
        index: null,
        records: const <String, String>{},
        legacy: null,
        activeId: null,
        tombstones: const <String>{},
      ));

      expect(decoded.conversations, isEmpty);
      expect(decoded.activeId, isNull);
    });

    test('recovers unindexed per-thread records', () {
      final decoded = decodeHydrationPayload((
        index: null,
        records: recordsOf(<Conversation>[
          thread('one', updatedAtMs: 1),
          thread('two', updatedAtMs: 2),
        ]),
        legacy: null,
        activeId: 'two',
        tombstones: const <String>{},
      ));

      expect(decoded.conversations.map((c) => c.id), <String>['two', 'one']);
      expect(decoded.activeId, 'two');
    });

    test('the payload and the decoded snapshot cross an isolate', () async {
      final decoded = await compute(decodeHydrationPayload, (
        index: '["a"]',
        records: recordsOf(<Conversation>[
          thread('a', updatedAtMs: 4, text: 'isolated'),
        ]),
        legacy: null,
        activeId: 'a',
        tombstones: const <String>{},
      ));

      expect(decoded.activeId, 'a');
      expect(decoded.conversations.single.messages.single.text, 'isolated');
    });
  });

  group('ConversationService.stateFromSnapshot', () {
    late ConversationService repository;

    setUp(() async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();
      repository = ConversationService(PrefsConversationStore(prefs));
    });

    test('orders newest-first and keeps a valid active id', () {
      final state = repository.stateFromSnapshot((
        conversations: <Conversation>[
          thread('old', updatedAtMs: 1),
          thread('new', updatedAtMs: 2),
        ],
        activeId: 'old',
      ));

      expect(state.conversations.map((c) => c.id), <String>['new', 'old']);
      expect(state.activeId, 'old');
    });

    test('an unknown active id falls back to the newest thread', () {
      final state = repository.stateFromSnapshot((
        conversations: <Conversation>[
          thread('old', updatedAtMs: 1),
          thread('new', updatedAtMs: 2),
        ],
        activeId: 'gone',
      ));

      expect(state.activeId, 'new');
    });

    test('keeps every saved thread and its active id', () {
      final state = repository.stateFromSnapshot((
        conversations: <Conversation>[
          for (var i = 0; i < 150; i++) thread('c$i', updatedAtMs: i + 1),
        ],
        activeId: 'c0',
      ));

      expect(state.conversations, hasLength(150));
      expect(state.conversations.first.id, 'c149');
      expect(state.activeId, 'c0');
    });

    test('an empty snapshot starts one fresh empty thread', () {
      final state = repository.stateFromSnapshot((
        conversations: const <Conversation>[],
        activeId: null,
      ));

      expect(state.conversations, hasLength(1));
      expect(state.activeId, state.conversations.first.id);
      expect(state.messages, isEmpty);
    });

    test('seeds the monotonic clock from the snapshot', () {
      final future = DateTime.now().millisecondsSinceEpoch + 100000;

      repository.stateFromSnapshot((
        conversations: <Conversation>[thread('a', updatedAtMs: future)],
        activeId: 'a',
      ));

      expect(repository.nowMs(), greaterThan(future));
    });
  });

  group('ChatNotifier initial snapshot', () {
    test('seeds from the provider instead of re-reading the store', () async {
      final container = await buildChatContainer(
        extraOverrides: <Override>[
          initialChatSnapshotProvider.overrideWithValue((
            conversations: <Conversation>[
              thread('snapshot', updatedAtMs: 10, text: 'preloaded'),
            ],
            activeId: 'snapshot',
          )),
        ],
      );

      final state = container.read(chatProvider);

      expect(state.activeId, 'snapshot');
      expect(state.conversations, hasLength(1));
      expect(state.messages.single.text, 'preloaded');
    });

    test(
      'a seeded store writes only the touched record after hydration',
      () async {
        final _CountingPreferences prefs = _CountingPreferences();
        final indexedA = thread('a', updatedAtMs: 1, text: 'first');
        final indexedB = thread('b', updatedAtMs: 2, text: 'second');
        prefs.values
          ..[ConversationStore.conversationIdsKey] = '["b","a"]'
          ..[ConversationStore.activeIdKey] = 'a'
          ..[ConversationStore.conversationKey('a')] = indexedA.encode()
          ..[ConversationStore.conversationKey('b')] = indexedB.encode();

        final store = PrefsConversationStore(prefs);
        final payload = store.readHydrationPayload();
        final snapshot = decodeHydrationPayload(payload);
        store.seedFromHydration(payload, snapshot);
        prefs.setStringKeys.clear();

        final container = await buildChatContainer(
          gateway: FakeAiGateway(),
          prefs: prefs,
          extraOverrides: <Override>[
            conversationStoreProvider.overrideWithValue(store),
            initialChatSnapshotProvider.overrideWithValue(snapshot),
          ],
        );
        expect(container.read(chatProvider).activeId, 'a');

        await container.read(chatProvider.notifier).send('hello');
        await pumpEventQueue();

        expect(
          prefs.setStringKeys
              .where(
                (key) =>
                    key.startsWith(ConversationStore.conversationKeyPrefix),
              )
              .toSet(),
          <String>{ConversationStore.conversationKey('a')},
          reason: 'only the touched thread may be rewritten',
        );
        expect(
          prefs.getString(ConversationStore.conversationKey('b')),
          indexedB.encode(),
          reason: 'an unchanged thread must not be rewritten',
        );
      },
    );

    test(
      'the first save writes per-thread records but keeps the legacy blob',
      () async {
        SharedPreferences.setMockInitialValues(<String, Object>{
          ConversationStore.conversationsKey: Conversation.encodeAll(
            <Conversation>[thread('legacy', updatedAtMs: 5, text: 'old')],
          ),
          ConversationStore.activeIdKey: 'legacy',
        });
        final prefs = await SharedPreferences.getInstance();
        final snapshot = decodeHydrationPayload(
          PrefsConversationStore(prefs).readHydrationPayload(),
        );
        final container = await buildChatContainer(
          gateway: FakeAiGateway(),
          prefs: prefs,
          extraOverrides: <Override>[
            initialChatSnapshotProvider.overrideWithValue(snapshot),
          ],
        );
        expect(container.read(chatProvider).activeId, 'legacy');

        await container.read(chatProvider.notifier).send('new');
        await pumpEventQueue();

        expect(
          prefs.getString(ConversationStore.conversationsKey),
          isNotNull,
          reason: 'saveAll cannot prove the blob is fully represented',
        );
        expect(
          prefs.getString(ConversationStore.conversationKey('legacy')),
          isNotNull,
        );
        expect(
          prefs.getString(ConversationStore.conversationIdsKey),
          isNotNull,
        );
      },
    );
  });
}

/// A minimal [SharedPreferences] that records which keys a save touched.
class _CountingPreferences implements SharedPreferences {
  final Map<String, Object> values = <String, Object>{};
  final List<String> setStringKeys = <String>[];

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
    setStringKeys.add(key);
    values[key] = value;
    return true;
  }

  @override
  Future<bool> setBool(String key, bool value) async {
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

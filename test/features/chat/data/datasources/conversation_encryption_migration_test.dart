import 'dart:typed_data';

import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/core/data/crypto/conversation_cipher.dart';
import 'package:chat_ai_app/features/chat/domain/ports/conversation_store.dart';
import 'package:chat_ai_app/features/chat/data/datasources/prefs_conversation_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Uint8List key([int seed = 0]) => Uint8List.fromList(<int>[
    for (var i = 0; i < 32; i++) (i * 5 + seed) & 0xff,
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

  group('migrateToEncrypted', () {
    test('encrypts plaintext records and removes the legacy blob', () async {
      final plain = thread('plain', updatedAtMs: 1, text: 'old-plain');
      final shared = thread('shared', updatedAtMs: 5, text: 'newer-record');
      final olderShared = thread('shared', updatedAtMs: 2, text: 'older-blob');
      final prefs = _RecordingPreferences(<String, Object>{
        ConversationStore.conversationsKey: Conversation.encodeAll(
          <Conversation>[plain, olderShared],
        ),
        recordKey('shared'): shared.encode(),
      });
      final cipher = ConversationCipher(key());
      final store = PrefsConversationStore(prefs, cipher: cipher);

      final migrated = await store.migrateToEncrypted();

      expect(migrated, isTrue);
      expect(prefs.getString(ConversationStore.conversationsKey), isNull);
      for (final id in <String>['shared', 'plain']) {
        final raw = prefs.getString(recordKey(id));
        expect(raw, isNotNull);
        expect(
          cipher.isEnvelope(raw!),
          isTrue,
          reason: '$id must be encrypted',
        );
      }

      final reloaded = PrefsConversationStore(prefs, cipher: cipher).loadAll();
      expect(reloaded.map((c) => c.id), <String>['shared', 'plain']);
      expect(reloaded.map((c) => c.messages.single.text), <String>[
        'newer-record',
        'old-plain',
      ]);
    });

    test('a failed write keeps plaintext and the blob, then retries', () async {
      final plain = thread('a', updatedAtMs: 2, text: 'plain-a');
      final blocked = thread('b', updatedAtMs: 1, text: 'plain-b');
      final prefs = _RecordingPreferences(<String, Object>{
        ConversationStore
            .conversationsKey: Conversation.encodeAll(<Conversation>[
          thread('a', updatedAtMs: 1, text: 'old-a'),
          thread('b', updatedAtMs: 0, text: 'old-b'),
        ]),
        recordKey('a'): plain.encode(),
        recordKey('b'): blocked.encode(),
      });
      final cipher = ConversationCipher(key());
      final store = PrefsConversationStore(prefs, cipher: cipher);
      prefs.failSetStringKeys.add(recordKey('b'));

      final first = await store.migrateToEncrypted();

      expect(first, isFalse);
      expect(prefs.getString(ConversationStore.conversationsKey), isNotNull);
      expect(
        prefs.getString(recordKey('b')),
        blocked.encode(),
        reason: 'the failed record must keep its plaintext for the retry',
      );

      prefs.failSetStringKeys.clear();
      final retried = await store.migrateToEncrypted();

      expect(retried, isTrue);
      expect(prefs.getString(ConversationStore.conversationsKey), isNull);
      for (final id in <String>['a', 'b']) {
        expect(cipher.isEnvelope(prefs.getString(recordKey(id))!), isTrue);
      }
      final reloaded = PrefsConversationStore(prefs, cipher: cipher).loadAll();
      expect(reloaded.map((c) => c.messages.single.text), <String>[
        'plain-a',
        'plain-b',
      ]);
    });

    test(
      'removes a stale legacy blob even when the index is authoritative',
      () async {
        final a = thread('a', updatedAtMs: 2, text: 'a');
        final b = thread('b', updatedAtMs: 1, text: 'b');
        final prefs = _RecordingPreferences(<String, Object>{
          ConversationStore.conversationIdsKey: '["a","b"]',
          recordKey('a'): a.encode(),
          recordKey('b'): b.encode(),
          ConversationStore.conversationsKey: Conversation.encodeAll(
            <Conversation>[a, b],
          ),
        });
        final cipher = ConversationCipher(key());
        final store = PrefsConversationStore(prefs, cipher: cipher);

        expect(await store.migrateToEncrypted(), isTrue);

        expect(
          prefs.getString(ConversationStore.conversationsKey),
          isNull,
          reason: 'a fully represented legacy blob is redundant once encrypted',
        );
      },
    );

    test('seeds the write cache so an unchanged save writes nothing', () async {
      final a = thread('a', updatedAtMs: 2, text: 'a');
      final b = thread('b', updatedAtMs: 1, text: 'b');
      final prefs = _RecordingPreferences(<String, Object>{
        ConversationStore.conversationIdsKey: '["a","b"]',
        recordKey('a'): a.encode(),
        recordKey('b'): b.encode(),
      });
      final store = PrefsConversationStore(
        prefs,
        cipher: ConversationCipher(key()),
      );

      expect(await store.migrateToEncrypted(), isTrue);
      prefs.setStringKeys.clear();

      expect(await store.saveAll(<Conversation>[a, b]), isTrue);
      expect(
        prefs.setStringKeys,
        isEmpty,
        reason: 'migration must seed the fingerprint caches it wrote',
      );
    });
  });
}

/// A [SharedPreferences] fake that records writes and can refuse selected keys.
class _RecordingPreferences implements SharedPreferences {
  _RecordingPreferences(this.values);

  final Map<String, Object> values;
  final List<String> setStringKeys = <String>[];
  final Set<String> failSetStringKeys = <String>{};

  @override
  String? getString(String key) => values[key] as String?;

  @override
  Set<String> getKeys() => Set<String>.from(values.keys);

  @override
  bool containsKey(String key) => values.containsKey(key);

  @override
  Future<bool> setString(String key, String value) async {
    setStringKeys.add(key);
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

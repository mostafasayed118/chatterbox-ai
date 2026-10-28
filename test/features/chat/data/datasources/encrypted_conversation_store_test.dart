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

  Future<SharedPreferences> prefsWith(Map<String, Object> values) async {
    SharedPreferences.setMockInitialValues(values);
    return SharedPreferences.getInstance();
  }

  group('PrefsConversationStore with a cipher', () {
    test('saves an encrypted envelope and reloads the plaintext', () async {
      final prefs = await prefsWith(<String, Object>{});
      final cipher = ConversationCipher(key());
      final store = PrefsConversationStore(prefs, cipher: cipher);

      await store.saveAll(<Conversation>[
        thread('a', text: 'SENTINEL-MESSAGE'),
      ]);

      final raw = prefs.getString(recordKey('a'))!;
      expect(raw, isNot(contains('SENTINEL-MESSAGE')));
      expect(raw, isNot(contains('"id":"a"')));
      expect(cipher.isEnvelope(raw), isTrue);
      expect(
        PrefsConversationStore(
          prefs,
          cipher: cipher,
        ).loadAll().single.messages.single.text,
        'SENTINEL-MESSAGE',
      );
    });

    test('keeps the id index and active id plaintext', () async {
      final prefs = await prefsWith(<String, Object>{});
      final store = PrefsConversationStore(
        prefs,
        cipher: ConversationCipher(key()),
      );

      await store.saveAll(<Conversation>[thread('a', text: 'secret')]);
      await store.saveActiveId('a');

      expect(prefs.getString(ConversationStore.conversationIdsKey), '["a"]');
      expect(prefs.getString(ConversationStore.activeIdKey), 'a');
      expect(
        prefs.getString(recordKey('a')),
        isNot(contains('secret')),
        reason: 'only the record holds ciphertext; ids stay plaintext',
      );
    });

    test('loads mixed legacy plaintext and encrypted records', () async {
      final plain = thread('plain', updatedAtMs: 1, text: 'plain-text');
      final encrypted = thread(
        'encrypted',
        updatedAtMs: 2,
        text: 'cipher-text',
      );
      final cipher = ConversationCipher(key());
      final prefs = await prefsWith(<String, Object>{
        ConversationStore.conversationIdsKey: '["encrypted","plain"]',
        recordKey('plain'): plain.encode(),
        recordKey('encrypted'): cipher.encrypt(encrypted.encode()),
      });

      final loaded = PrefsConversationStore(prefs, cipher: cipher).loadAll();

      expect(loaded.map((c) => c.id), <String>['encrypted', 'plain']);
      expect(loaded.map((c) => c.messages.single.text), <String>[
        'cipher-text',
        'plain-text',
      ]);
    });

    test(
      'skips a corrupt envelope without crashing or overwriting it',
      () async {
        const corrupt =
            '{"v":2,"alg":"A256GCM","n":"AAAAAAAAAAAAAAAA","c":"AAAA"}';
        final good = thread('good', updatedAtMs: 2, text: 'kept');
        final cipher = ConversationCipher(key());
        final prefs = await prefsWith(<String, Object>{
          ConversationStore.conversationIdsKey: '["good","bad"]',
          recordKey('good'): cipher.encrypt(good.encode()),
          recordKey('bad'): corrupt,
        });

        final loaded = PrefsConversationStore(prefs, cipher: cipher).loadAll();

        expect(loaded.map((c) => c.id), <String>['good']);
        expect(loaded.single.messages.single.text, 'kept');
        await pumpEventQueue();
        expect(
          prefs.getString(recordKey('bad')),
          corrupt,
          reason:
              'an undecryptable envelope is preserved for a future correct key',
        );
      },
    );

    test('re-encrypts a legacy plaintext record on the next save', () async {
      final legacy = thread('a', updatedAtMs: 3, text: 'legacy-plain');
      final cipher = ConversationCipher(key());
      final prefs = await prefsWith(<String, Object>{
        ConversationStore.conversationIdsKey: '["a"]',
        recordKey('a'): legacy.encode(),
      });
      final store = PrefsConversationStore(prefs, cipher: cipher);

      final loaded = store.loadAll();
      await store.saveAll(loaded);

      expect(cipher.isEnvelope(prefs.getString(recordKey('a'))!), isTrue);
      expect(
        PrefsConversationStore(
          prefs,
          cipher: cipher,
        ).loadAll().single.messages.single.text,
        'legacy-plain',
      );
    });

    test('a record encrypted with another key is skipped, not fatal', () async {
      final other = thread('other', updatedAtMs: 2, text: 'other-key');
      final mine = thread('mine', updatedAtMs: 1, text: 'mine');
      final prefs = await prefsWith(<String, Object>{
        ConversationStore.conversationIdsKey: '["other","mine"]',
        recordKey('other'): ConversationCipher(key(1)).encrypt(other.encode()),
        recordKey('mine'): ConversationCipher(key()).encrypt(mine.encode()),
      });

      final loaded =
          PrefsConversationStore(
            prefs,
            cipher: ConversationCipher(key()),
          ).loadAll();

      expect(loaded.map((c) => c.id), <String>['mine']);
      await pumpEventQueue();
      expect(
        prefs.getString(recordKey('other')),
        isNot(contains('other-key')),
        reason: 'an undecryptable record must never be exposed as plaintext',
      );
      expect(
        prefs.containsKey(recordKey('other')),
        isTrue,
        reason: 'the ciphertext must survive for a future correct key',
      );
    });
  });
}

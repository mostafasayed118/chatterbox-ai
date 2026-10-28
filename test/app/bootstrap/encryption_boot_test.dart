import 'dart:convert';
import 'dart:typed_data';

import 'package:chat_ai_app/app/app.dart';
import 'package:chat_ai_app/app/bootstrap/bootstrap.dart';
import 'package:chat_ai_app/app/bootstrap/bootstrap_result.dart';
import 'package:chat_ai_app/app/shell/boot_loader.dart';
import 'package:chat_ai_app/app/di/app_providers.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/core/data/crypto/conversation_cipher.dart';
import 'package:chat_ai_app/features/chat/data/mappers/conversation_hydration.dart';
import 'package:chat_ai_app/features/chat/domain/ports/conversation_store.dart';
import 'package:chat_ai_app/core/data/keys/memory_key_store.dart';
import 'package:chat_ai_app/features/recovery/data/recovery_code_service.dart';
import 'package:chat_ai_app/features/recovery/presentation/providers/recovery_providers.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversation_providers.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/initial_chat_snapshot.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/l10n.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Uint8List key([int seed = 0]) => Uint8List.fromList(<int>[
    for (var i = 0; i < 32; i++) (i * 3 + seed) & 0xff,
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

  Future<SharedPreferences> bootPreferences(Map<String, Object> values) async {
    SharedPreferences.setMockInitialValues(values);
    return SharedPreferences.getInstance();
  }

  Future<BootstrapResult> boot(
    SharedPreferences prefs, {
    ConversationKeyStore? conversationKeyStore,
    bool encryptConversations = true,
    Future<InitialChatSnapshot> Function(ConversationHydrationPayload)? decode,
  }) {
    return bootstrapApp(
      loadPreferences: () async => prefs,
      keyStore: MemoryKeyStore(),
      conversationKeyStore: conversationKeyStore,
      encryptConversations: encryptConversations,
      decode: decode,
    );
  }

  group('bootstrapApp conversation encryption', () {
    test(
      'first boot creates a 32-byte key and encrypts new conversations',
      () async {
        final prefs = await bootPreferences(<String, Object>{});
        final keyStore = MemoryConversationKeyStore();

        final result = await boot(prefs, conversationKeyStore: keyStore);

        expect(keyStore.loadCalls, 1);
        expect(keyStore.storedKey, hasLength(32));
        await result.conversationStore.saveAll(<Conversation>[
          thread('a', text: 'SENTINEL-BOOT'),
        ]);
        final raw = prefs.getString(recordKey('a'))!;
        expect(raw, isNot(contains('SENTINEL-BOOT')));
        expect(ConversationCipher(keyStore.storedKey!).isEnvelope(raw), isTrue);
      },
    );

    test('a later boot decrypts the saved history with the same key', () async {
      final saved = thread('a', updatedAtMs: 5, text: 'secret-history');
      final cipher = ConversationCipher(key());
      final prefs = await bootPreferences(<String, Object>{
        ConversationStore.conversationIdsKey: '["a"]',
        ConversationStore.activeIdKey: 'a',
        recordKey('a'): cipher.encrypt(saved.encode()),
      });
      final keyStore = MemoryConversationKeyStore(key());

      final result = await boot(prefs, conversationKeyStore: keyStore);

      expect(result.initialChatSnapshot.activeId, 'a');
      expect(
        result.initialChatSnapshot.conversations.single.messages.single.text,
        'secret-history',
      );
      expect(keyStore.loadCalls, 1);
    });

    test('a missing key with existing ciphertext fails boot', () async {
      final saved = thread('a', text: 'secret');
      final cipher = ConversationCipher(key());
      final prefs = await bootPreferences(<String, Object>{
        ConversationStore.conversationIdsKey: '["a"]',
        recordKey('a'): cipher.encrypt(saved.encode()),
      });

      await expectLater(
        boot(prefs, conversationKeyStore: MemoryConversationKeyStore()),
        throwsA(isA<ConversationKeyException>()),
      );
    });

    testWidgets(
      'a transient key-store failure shows the retryable error and then succeeds',
      (tester) async {
        final saved = thread('a', text: 'secret');
        final cipher = ConversationCipher(key());
        final prefs = await bootPreferences(<String, Object>{
          ConversationStore.conversationIdsKey: '["a"]',
          recordKey('a'): cipher.encrypt(saved.encode()),
        });
        final keyStore = MemoryConversationKeyStore(key())..failLoads = 1;

        await tester.pumpWidget(
          BootLoader(
            bootstrap:
                () => boot(
                  prefs,
                  conversationKeyStore: keyStore,
                  // The isolate decode is covered by the non-widget tests; the
                  // widget clock cannot settle while an isolate is running.
                  decode:
                      (payload) async =>
                          decodeHydrationPayload(payload, key: key()),
                ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text(enL10n.startupErrorTitle), findsOneWidget);
        expect(find.byType(MyApp), findsNothing);

        await tester.tap(find.text(enL10n.retry));
        await tester.pumpAndSettle();

        expect(find.byType(MyApp), findsOneWidget);
        expect(
          find.text(enL10n.startupErrorTitle),
          findsNothing,
          reason: 'the retry must recover after the transient key failure',
        );
      },
    );

    test(
      'disabling encryption writes plaintext and never reads the key store',
      () async {
        final prefs = await bootPreferences(<String, Object>{});
        final keyStore = MemoryConversationKeyStore();

        final result = await boot(
          prefs,
          conversationKeyStore: keyStore,
          encryptConversations: false,
        );

        expect(keyStore.loadCalls, 0);
        await result.conversationStore.saveAll(<Conversation>[
          thread('a', text: 'PLAIN-BOOT'),
        ]);
        expect(prefs.getString(recordKey('a')), contains('PLAIN-BOOT'));
      },
    );

    test('a plaintext history is encrypted on first boot', () async {
      final legacy = thread('a', updatedAtMs: 2, text: 'legacy-kept');
      final prefs = await bootPreferences(<String, Object>{
        ConversationStore.conversationIdsKey: '["a"]',
        ConversationStore.activeIdKey: 'a',
        recordKey('a'): legacy.encode(),
      });
      final keyStore = MemoryConversationKeyStore();

      final result = await boot(prefs, conversationKeyStore: keyStore);

      expect(
        result.initialChatSnapshot.conversations.single.messages.single.text,
        'legacy-kept',
      );
      expect(result.conversationMigrationFailed, isFalse);
      final raw = prefs.getString(recordKey('a'))!;
      expect(ConversationCipher(keyStore.storedKey!).isEnvelope(raw), isTrue);
    });

    test(
      'a wrong key with exact envelopes fails boot and keeps history',
      () async {
        final saved = thread('a', text: 'secret');
        final cipher = ConversationCipher(key());
        final prefs = await bootPreferences(<String, Object>{
          ConversationStore.conversationIdsKey: '["a"]',
          recordKey('a'): cipher.encrypt(saved.encode()),
        });
        final storedEnvelope = prefs.getString(recordKey('a'));

        await expectLater(
          boot(prefs, conversationKeyStore: MemoryConversationKeyStore(key(9))),
          throwsA(isA<ConversationKeyException>()),
        );
        expect(prefs.getString(recordKey('a')), storedEnvelope);
      },
    );

    test(
      'a missing key with only a future-version envelope fails boot',
      () async {
        final future = thread('a', text: 'future').toJson();
        final prefs = await bootPreferences(<String, Object>{
          ConversationStore.conversationIdsKey: '["a"]',
          recordKey('a'): jsonEncode(<String, Object?>{
            ...future,
            'v': 3,
            'alg': 'A256GCM',
            'n': 'AAAAAAAAAAAAAAAA',
            'c': 'AAAA',
          }),
        });

        await expectLater(
          boot(prefs, conversationKeyStore: MemoryConversationKeyStore()),
          throwsA(isA<ConversationKeyException>()),
        );
      },
    );

    test(
      'a future-version envelope is preserved with an existing key',
      () async {
        final future = jsonEncode(<String, Object?>{
          ...thread('a', text: 'future').toJson(),
          'v': 3,
          'alg': 'A256GCM',
          'n': 'AAAAAAAAAAAAAAAA',
          'c': 'AAAA',
        });
        final prefs = await bootPreferences(<String, Object>{
          ConversationStore.conversationIdsKey: '["a"]',
          recordKey('a'): future,
        });
        final keyStore = MemoryConversationKeyStore(key());

        final result = await boot(prefs, conversationKeyStore: keyStore);

        expect(result.initialChatSnapshot.conversations, isEmpty);
        expect(result.conversationMigrationFailed, isTrue);
        expect(prefs.getString(recordKey('a')), future);
      },
    );

    test(
      'a missing key with only an encrypted legacy blob fails boot',
      () async {
        final cipher = ConversationCipher(key());
        final prefs = await bootPreferences(<String, Object>{
          ConversationStore.conversationsKey: cipher.encrypt(
            Conversation.encodeAll(<Conversation>[thread('a', text: 'legacy')]),
          ),
        });

        await expectLater(
          boot(prefs, conversationKeyStore: MemoryConversationKeyStore()),
          throwsA(isA<ConversationKeyException>()),
        );
      },
    );

    test('reset deletes conversations and the key, then boots empty', () async {
      final cipher = ConversationCipher(key());
      final prefs = await bootPreferences(<String, Object>{
        ConversationStore.conversationIdsKey: '["a"]',
        ConversationStore.activeIdKey: 'a',
        ConversationStore.deletedConversationIdsKey: '["gone"]',
        ConversationStore.conversationsKey: cipher.encrypt(
          Conversation.encodeAll(<Conversation>[thread('b')]),
        ),
        recordKey('a'): cipher.encrypt(thread('a', text: 'secret').encode()),
      });
      final keyStore = MemoryConversationKeyStore(key());

      await resetConversationStorageData(
        preferences: prefs,
        conversationKeyStore: keyStore,
      );

      expect(keyStore.storedKey, isNull);
      for (final key in prefs.getKeys()) {
        expect(
          key.startsWith(ConversationStore.conversationKeyPrefix) ||
              key == ConversationStore.conversationIdsKey ||
              key == ConversationStore.activeIdKey ||
              key == ConversationStore.conversationsKey ||
              key == ConversationStore.deletedConversationIdsKey,
          isFalse,
          reason: '$key survived the reset',
        );
      }

      final result = await boot(prefs, conversationKeyStore: keyStore);
      expect(result.initialChatSnapshot.conversations, isEmpty);
      expect(keyStore.storedKey, isNotNull);
    });

    testWidgets('the key error screen offers a confirmed destructive reset', (
      tester,
    ) async {
      final cipher = ConversationCipher(key());
      final prefs = await bootPreferences(<String, Object>{
        ConversationStore.conversationIdsKey: '["a"]',
        recordKey('a'): cipher.encrypt(thread('a', text: 'secret').encode()),
      });
      final keyStore = MemoryConversationKeyStore(key(9));
      int resets = 0;

      Future<void> reset() async {
        resets++;
        await resetConversationStorageData(
          preferences: prefs,
          conversationKeyStore: keyStore,
        );
      }

      await tester.pumpWidget(
        BootLoader(
          bootstrap:
              () => boot(
                prefs,
                conversationKeyStore: keyStore,
                decode:
                    (payload) async => decodeHydrationPayload(
                      payload,
                      key: keyStore.storedKey,
                    ),
              ),
          reset: reset,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(enL10n.startupErrorTitle), findsOneWidget);
      expect(find.text(enL10n.settingsClearAllChats), findsOneWidget);

      await tester.tap(find.text(enL10n.settingsClearAllChats));
      await tester.pumpAndSettle();
      await tester.tap(find.text(enL10n.cancel));
      await tester.pumpAndSettle();

      expect(resets, 0);
      expect(find.text(enL10n.startupErrorTitle), findsOneWidget);

      await tester.tap(find.text(enL10n.settingsClearAllChats));
      await tester.pumpAndSettle();
      await tester.tap(find.text(enL10n.deleteAllChatsConfirm));
      await tester.pumpAndSettle();

      expect(resets, 1);
      expect(find.byType(MyApp), findsOneWidget);
    });

    test('boot exposes the active cipher without exposing key bytes', () async {
      final prefs = await bootPreferences(<String, Object>{});
      final keyStore = MemoryConversationKeyStore();

      final result = await boot(prefs, conversationKeyStore: keyStore);
      final container = ProviderContainer(overrides: result.overrides);
      addTearDown(container.dispose);

      final cipher = container.read(conversationCipherProvider);
      expect(cipher, isNotNull);
      expect(cipher!.key, keyStore.storedKey);
      expect(
        (container.read(recoveryCodeServiceProvider) as RecoveryCodeService)
            .cipher,
        cipher,
      );
    });

    test('a plaintext boot exposes a null cipher', () async {
      final prefs = await bootPreferences(<String, Object>{});

      final result = await boot(
        prefs,
        conversationKeyStore: MemoryConversationKeyStore(),
        encryptConversations: false,
      );
      final container = ProviderContainer(overrides: result.overrides);
      addTearDown(container.dispose);

      expect(container.read(conversationCipherProvider), isNull);
      expect(
        (container.read(recoveryCodeServiceProvider) as RecoveryCodeService)
            .cipher,
        isNull,
      );
    });

    test('boot repairs wrong-typed recovery preferences', () async {
      final prefs = await bootPreferences(<String, Object>{
        RecoveryCodeStore.wrappedKey: 42,
        RecoveryCodeStore.skippedKey: 'yes',
      });

      await boot(prefs, conversationKeyStore: MemoryConversationKeyStore());

      expect(prefs.get(RecoveryCodeStore.wrappedKey), isNull);
      expect(prefs.get(RecoveryCodeStore.skippedKey), isNull);
    });

    test('reset removes the recovery envelope and skip marker', () async {
      final cipher = ConversationCipher(key());
      final prefs = await bootPreferences(<String, Object>{
        ConversationStore.conversationIdsKey: '["a"]',
        recordKey('a'): cipher.encrypt(thread('a', text: 'secret').encode()),
        RecoveryCodeStore.wrappedKey: '{"v":1}',
        RecoveryCodeStore.skippedKey: true,
      });
      final keyStore = MemoryConversationKeyStore(key());

      await resetConversationStorageData(
        preferences: prefs,
        conversationKeyStore: keyStore,
      );

      expect(prefs.get(RecoveryCodeStore.wrappedKey), isNull);
      expect(prefs.get(RecoveryCodeStore.skippedKey), isNull);
    });

    test('a newly created key clears a stale recovery envelope', () async {
      final prefs = await bootPreferences(<String, Object>{
        RecoveryCodeStore.wrappedKey: '{"v":1}',
        RecoveryCodeStore.skippedKey: true,
      });
      final keyStore = MemoryConversationKeyStore();

      await boot(prefs, conversationKeyStore: keyStore);

      expect(prefs.get(RecoveryCodeStore.wrappedKey), isNull);
      expect(prefs.get(RecoveryCodeStore.skippedKey), isNull);
      expect(keyStore.storedKey, isNotNull);
    });

    test('boot keeps an existing recovery envelope', () async {
      final cipher = ConversationCipher(key());
      final prefs = await bootPreferences(<String, Object>{
        ConversationStore.conversationIdsKey: '["a"]',
        recordKey('a'): cipher.encrypt(thread('a', text: 'kept').encode()),
        RecoveryCodeStore.wrappedKey: '{"v":1}',
      });

      await boot(
        prefs,
        conversationKeyStore: MemoryConversationKeyStore(key()),
      );

      expect(prefs.getString(RecoveryCodeStore.wrappedKey), '{"v":1}');
    });

    test('boot hands an incomplete migration to the app providers', () async {
      final legacy = thread('a', updatedAtMs: 2, text: 'kept-anyway');
      final prefs = _FailingWritePreferences(
        <String, Object>{
          ConversationStore.conversationIdsKey: '["a"]',
          recordKey('a'): legacy.encode(),
        },
        failSetStringKeys: <String>{recordKey('a')},
      );

      final result = await boot(
        prefs,
        conversationKeyStore: MemoryConversationKeyStore(),
      );
      final container = ProviderContainer(overrides: result.overrides);
      addTearDown(container.dispose);

      expect(result.conversationMigrationFailed, isTrue);
      expect(container.read(conversationMigrationFailedProvider), isTrue);
    });

    test('a failed migration is reported without blocking startup', () async {
      final legacy = thread('a', updatedAtMs: 2, text: 'kept-anyway');
      final prefs = _FailingWritePreferences(
        <String, Object>{
          ConversationStore.conversationIdsKey: '["a"]',
          recordKey('a'): legacy.encode(),
        },
        failSetStringKeys: <String>{recordKey('a')},
      );

      final result = await boot(
        prefs,
        conversationKeyStore: MemoryConversationKeyStore(),
      );

      expect(
        result.initialChatSnapshot.conversations.single.messages.single.text,
        'kept-anyway',
      );
      expect(result.conversationMigrationFailed, isTrue);
      expect(
        prefs.getString(recordKey('a')),
        legacy.encode(),
        reason: 'a failed migration must keep the plaintext record',
      );
    });
  });
}

/// A preferences fake whose selected record writes are refused.
class _FailingWritePreferences implements SharedPreferences {
  _FailingWritePreferences(this.values, {required this.failSetStringKeys});

  final Map<String, Object> values;
  final Set<String> failSetStringKeys;

  @override
  Object? get(String key) => values[key];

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

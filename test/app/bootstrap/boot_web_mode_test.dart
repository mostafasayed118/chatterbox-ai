import 'dart:typed_data';

import 'package:chat_ai_app/app/app.dart';
import 'package:chat_ai_app/app/bootstrap/bootstrap.dart';
import 'package:chat_ai_app/app/bootstrap/bootstrap_result.dart';
import 'package:chat_ai_app/app/shell/boot_loader.dart';
import 'package:chat_ai_app/app/di/app_providers.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/core/data/crypto/conversation_cipher.dart';
import 'package:chat_ai_app/features/chat/domain/ports/conversation_store.dart';
import 'package:chat_ai_app/features/chat/data/datasources/prefs_conversation_store.dart';
import 'package:chat_ai_app/features/chat/data/mappers/conversation_hydration.dart';
import 'package:chat_ai_app/core/data/keys/memory_key_store.dart';
import 'package:chat_ai_app/features/chat/data/datasources/memory_conversation_store.dart';
import 'package:chat_ai_app/core/data/crypto/secret_wrap.dart';
import 'package:chat_ai_app/core/data/keys/web_key_store.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/initial_chat_snapshot.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/l10n.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Uint8List webKey([int seed = 0]) => Uint8List.fromList(<int>[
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

  Future<SharedPreferences> bootPreferences(Map<String, Object> values) async {
    SharedPreferences.setMockInitialValues(values);
    return SharedPreferences.getInstance();
  }

  Future<BootstrapResult> boot(
    SharedPreferences prefs, {
    bool? webMode,
    Uint8List? webKey,
    bool webSessionOnly = false,
    ConversationKeyStore? conversationKeyStore,
    bool? encryptConversations,
    Future<InitialChatSnapshot> Function(ConversationHydrationPayload)? decode,
  }) {
    return bootstrapApp(
      loadPreferences: () async => prefs,
      keyStore: MemoryKeyStore(),
      conversationKeyStore: conversationKeyStore,
      encryptConversations: encryptConversations,
      webMode: webMode,
      webKey: webKey,
      webSessionOnly: webSessionOnly,
      decode: decode,
    );
  }

  group('bootstrapApp web mode', () {
    test('a web key encrypts legacy records and loads the history', () async {
      final legacy = thread('a', updatedAtMs: 5, text: 'LEGACY-WEB-SENTINEL');
      final prefs = await bootPreferences(<String, Object>{
        ConversationStore.conversationIdsKey: '["a"]',
        ConversationStore.activeIdKey: 'a',
        ConversationStore.conversationKey('a'): legacy.encode(),
      });
      final keyStore = MemoryConversationKeyStore();

      final result = await boot(
        prefs,
        webMode: true,
        webKey: webKey(),
        conversationKeyStore: keyStore,
      );

      expect(
        keyStore.loadCalls,
        0,
        reason: 'web must not use the OS key store',
      );
      expect(result.conversationCipher, isNotNull);
      expect(result.conversationCipher!.key, webKey());
      expect(result.initialChatSnapshot.activeId, 'a');
      expect(
        result.initialChatSnapshot.conversations.single.messages.single.text,
        'LEGACY-WEB-SENTINEL',
      );
      final raw = prefs.getString(ConversationStore.conversationKey('a'))!;
      expect(raw, isNot(contains('LEGACY-WEB-SENTINEL')));
      expect(ConversationCipher(webKey()).isEnvelope(raw), isTrue);
      expect(
        prefs.getString(ConversationStore.conversationsKey),
        isNull,
        reason: 'the migrated legacy blob must be removed',
      );

      final container = ProviderContainer(overrides: result.overrides);
      addTearDown(container.dispose);
      expect(
        container.read(conversationCipherProvider),
        same(result.conversationCipher),
      );
    });

    test('a web key decrypts an existing envelope and new saves', () async {
      final old = thread('a', updatedAtMs: 5, text: 'encrypted-history');
      final prefs = await bootPreferences(<String, Object>{
        ConversationStore.conversationIdsKey: '["a"]',
        ConversationStore.activeIdKey: 'a',
        ConversationStore.conversationKey('a'): ConversationCipher(
          webKey(),
        ).encrypt(old.encode()),
      });

      final result = await boot(prefs, webMode: true, webKey: webKey());

      expect(
        result.initialChatSnapshot.conversations.single.messages.single.text,
        'encrypted-history',
      );
      await result.conversationStore.saveAll(<Conversation>[
        thread('b', text: 'NEW-SENTINEL'),
      ]);
      final stored = prefs.getString(ConversationStore.conversationKey('b'))!;
      expect(stored, isNot(contains('NEW-SENTINEL')));
      expect(ConversationCipher(webKey()).isEnvelope(stored), isTrue);
    });

    test('missing web key throws WebKeyRequiredException', () async {
      final prefs = await bootPreferences(<String, Object>{});

      await expectLater(
        boot(prefs, webMode: true),
        throwsA(isA<WebKeyRequiredException>()),
      );
    });

    test(
      'session-only starts empty and never touches chat preferences',
      () async {
        final legacy = thread('a', text: 'PLAINTEXT-WEB');
        final values = <String, Object>{
          ConversationStore.conversationIdsKey: '["a"]',
          ConversationStore.activeIdKey: 'a',
          ConversationStore.conversationsKey: Conversation.encodeAll(
            <Conversation>[legacy],
          ),
          ConversationStore.conversationKey('a'): legacy.encode(),
        };
        final prefs = await bootPreferences(values);
        final keyStore = MemoryConversationKeyStore();
        var decodeCalls = 0;

        final result = await boot(
          prefs,
          webMode: true,
          webSessionOnly: true,
          conversationKeyStore: keyStore,
          decode: (payload) async {
            decodeCalls++;
            return (conversations: <Conversation>[], activeId: null);
          },
        );

        expect(keyStore.loadCalls, 0);
        expect(
          decodeCalls,
          0,
          reason: 'session-only must not hydrate disk data',
        );
        expect(result.conversationStore, isA<MemoryConversationStore>());
        expect(result.conversationCipher, isNull);
        expect(result.initialChatSnapshot.conversations, isEmpty);
        expect(result.initialChatSnapshot.activeId, isNull);
        expect(result.conversationStore.loadAll(), isEmpty);

        await result.conversationStore.saveAll(<Conversation>[
          thread('memory', text: 'SESSION'),
        ]);
        await result.conversationStore.saveActiveId('memory');
        await result.conversationStore.migrateToEncrypted();

        expect(
          prefs.getString(ConversationStore.conversationKey('a')),
          legacy.encode(),
        );
        expect(prefs.getString(ConversationStore.conversationIdsKey), '["a"]');
        expect(prefs.getString(ConversationStore.activeIdKey), 'a');
        expect(
          prefs.getString(ConversationStore.conversationsKey),
          Conversation.encodeAll(<Conversation>[legacy]),
        );
        expect(
          prefs.getString(ConversationStore.conversationKey('memory')),
          isNull,
        );
        expect(prefs.getKeys(), values.keys.toSet());
      },
    );

    test('the native path ignores web keys and keeps its own key', () async {
      final prefs = await bootPreferences(<String, Object>{});
      final keyStore = MemoryConversationKeyStore(webKey(7));

      final result = await boot(
        prefs,
        webKey: webKey(3),
        conversationKeyStore: keyStore,
        encryptConversations: true,
      );

      expect(keyStore.loadCalls, 1);
      expect(result.conversationCipher!.key, webKey(7));
      expect(result.conversationStore, isA<PrefsConversationStore>());
    });

    test('an explicit webMode false keeps the plaintext native path', () async {
      final prefs = await bootPreferences(<String, Object>{});

      final result = await boot(
        prefs,
        webMode: false,
        webKey: webKey(),
        encryptConversations: false,
      );

      expect(result.conversationCipher, isNull);
      expect(result.conversationStore, isA<PrefsConversationStore>());
    });
  });

  group('BootLoader web mode', () {
    Future<SharedPreferences> emptyPreferences() async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      return SharedPreferences.getInstance();
    }

    testWidgets('shows the encryption gate before any bootstrap', (
      tester,
    ) async {
      await emptyPreferences();
      var calls = 0;

      await tester.pumpWidget(
        BootLoader(
          webMode: true,
          webKeyWrap: KeyWrap(iterations: 7, offloadKdf: false),
          webBootstrap: ({
            required Uint8List? webKey,
            required bool sessionOnly,
          }) async {
            calls++;
            return bootstrapApp(webMode: true, webSessionOnly: true);
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(enL10n.webSetupTitle), findsOneWidget);
      expect(find.text(enL10n.webSessionOnly), findsOneWidget);
      expect(calls, 0, reason: 'boot must wait for the gate');
      expect(find.byType(MyApp), findsNothing);
    });

    testWidgets('setup hands boot a 32-byte key', (tester) async {
      final prefs = await emptyPreferences();
      final calls = <({Uint8List? key, bool sessionOnly})>[];

      await tester.pumpWidget(
        BootLoader(
          webMode: true,
          webKeyWrap: KeyWrap(iterations: 7, offloadKdf: false),
          webBootstrap: ({
            required Uint8List? webKey,
            required bool sessionOnly,
          }) async {
            calls.add((key: webKey, sessionOnly: sessionOnly));
            return bootstrapApp(
              loadPreferences: () async => prefs,
              keyStore: MemoryKeyStore(),
              webMode: true,
              webKey: webKey,
              webSessionOnly: sessionOnly,
              decode: (payload) async => decodeHydrationPayload(payload),
            );
          },
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byType(TextField).at(0),
        'correct horse battery',
      );
      await tester.enterText(
        find.byType(TextField).at(1),
        'correct horse battery',
      );
      await tester.tap(find.text(enL10n.webSetupAction));
      await tester.pumpAndSettle();

      expect(calls, hasLength(1));
      expect(calls.single.key, hasLength(32));
      expect(calls.single.sessionOnly, isFalse);
      expect(find.byType(MyApp), findsOneWidget);
    });

    testWidgets('session-only hands boot no key', (tester) async {
      final prefs = await emptyPreferences();
      final calls = <({Uint8List? key, bool sessionOnly})>[];

      await tester.pumpWidget(
        BootLoader(
          webMode: true,
          webKeyWrap: KeyWrap(iterations: 7, offloadKdf: false),
          webBootstrap: ({
            required Uint8List? webKey,
            required bool sessionOnly,
          }) async {
            calls.add((key: webKey, sessionOnly: sessionOnly));
            return bootstrapApp(
              loadPreferences: () async => prefs,
              keyStore: MemoryKeyStore(),
              webMode: true,
              webKey: webKey,
              webSessionOnly: sessionOnly,
            );
          },
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text(enL10n.webSessionOnly));
      await tester.pumpAndSettle();

      expect(calls, hasLength(1));
      expect(calls.single.key, isNull);
      expect(calls.single.sessionOnly, isTrue);
      expect(find.byType(MyApp), findsOneWidget);
    });

    testWidgets('a missing key returns to the gate, not the error screen', (
      tester,
    ) async {
      final prefs = await emptyPreferences();
      var calls = 0;

      await tester.pumpWidget(
        BootLoader(
          webMode: true,
          webKeyWrap: KeyWrap(iterations: 7, offloadKdf: false),
          webBootstrap: ({
            required Uint8List? webKey,
            required bool sessionOnly,
          }) async {
            calls++;
            if (calls == 1) {
              throw const WebKeyRequiredException('the gate was bypassed');
            }
            return bootstrapApp(
              loadPreferences: () async => prefs,
              keyStore: MemoryKeyStore(),
              webMode: true,
              webKey: webKey,
              webSessionOnly: sessionOnly,
              decode: (payload) async => decodeHydrationPayload(payload),
            );
          },
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text(enL10n.webSessionOnly));
      await tester.pumpAndSettle();

      expect(calls, 1);
      expect(find.text(enL10n.webSetupTitle), findsOneWidget);
      expect(find.text(enL10n.startupErrorTitle), findsNothing);
      expect(find.byType(MyApp), findsNothing);

      await tester.enterText(
        find.byType(TextField).at(0),
        'correct horse battery',
      );
      await tester.enterText(
        find.byType(TextField).at(1),
        'correct horse battery',
      );
      await tester.tap(find.text(enL10n.webSetupAction));
      await tester.pumpAndSettle();

      expect(calls, 2);
      expect(find.byType(MyApp), findsOneWidget);
    });

    testWidgets('webMode false keeps the native bootstrap path', (
      tester,
    ) async {
      final prefs = await emptyPreferences();
      var calls = 0;

      await tester.pumpWidget(
        BootLoader(
          webMode: false,
          bootstrap: () {
            calls++;
            return _bootstrapPlaintext(prefs);
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(calls, 1);
      expect(find.text(enL10n.webSetupTitle), findsNothing);
      expect(find.byType(MyApp), findsOneWidget);
    });
  });
}

Future<BootstrapResult> _bootstrapPlaintext(SharedPreferences prefs) {
  return bootstrapApp(
    loadPreferences: () async => prefs,
    keyStore: MemoryKeyStore(),
    encryptConversations: false,
    decode: (payload) async => decodeHydrationPayload(payload),
  );
}

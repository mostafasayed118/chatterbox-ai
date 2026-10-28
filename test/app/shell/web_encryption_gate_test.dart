import 'dart:typed_data';

import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/core/data/crypto/conversation_cipher.dart';
import 'package:chat_ai_app/features/chat/domain/ports/conversation_store.dart';
import 'package:chat_ai_app/features/recovery/data/recovery_code_service.dart';
import 'package:chat_ai_app/core/data/crypto/secret_wrap.dart';
import 'package:chat_ai_app/core/data/keys/web_key_store.dart';
import 'package:chat_ai_app/app/shell/web_encryption_gate.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/l10n.dart';

class _Ready {
  const _Ready(this.key, this.sessionOnly);

  final Uint8List? key;
  final bool sessionOnly;
}

/// Preferences whose writes are refused without touching the values.
class _RefusingPreferences implements SharedPreferences {
  _RefusingPreferences(this.values);

  final Map<String, Object> values;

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
  Future<bool> setString(String key, String value) async => false;

  @override
  Future<bool> setBool(String key, bool value) async => false;

  @override
  Future<bool> remove(String key) async => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Preferences where the web key is removed but a chat record is not.
class _PartialResetPreferences implements SharedPreferences {
  _PartialResetPreferences(this.values);

  final Map<String, Object> values;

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
    if (key.startsWith(ConversationStore.conversationKeyPrefix)) return false;
    values.remove(key);
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const String passphrase = 'correct horse battery';
  const String newPassphrase = 'a brand new passphrase';

  Uint8List key([int seed = 0]) => Uint8List.fromList(<int>[
    for (var i = 0; i < 32; i++) (i * 5 + seed) & 0xff,
  ]);

  Conversation thread(String id, {String text = 'saved chat'}) => Conversation(
    id: id,
    updatedAtMs: 1,
    messages: <Message>[Message(text: text, role: MessageRole.user)],
  );

  Future<SharedPreferences> mockPreferences([
    Map<String, Object> values = const <String, Object>{},
  ]) async {
    SharedPreferences.setMockInitialValues(values);
    return SharedPreferences.getInstance();
  }

  Future<List<_Ready>> pumpGate(
    WidgetTester tester, {
    required SharedPreferences prefs,
    KeyWrap? keyWrap,
    Future<SharedPreferences> Function()? loadPreferences,
  }) async {
    final ready = <_Ready>[];
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: WebEncryptionGate(
          loadPreferences: loadPreferences ?? () async => prefs,
          keyWrap: keyWrap ?? KeyWrap(iterations: 7, offloadKdf: false),
          onReady: (Uint8List? key, {required bool sessionOnly}) {
            ready.add(_Ready(key, sessionOnly));
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    return ready;
  }

  Future<Uint8List> configure(
    SharedPreferences prefs, {
    KeyWrap? keyWrap,
    String pass = passphrase,
  }) async {
    final store = WebKeyStore(
      prefs,
      keyWrap: keyWrap ?? KeyWrap(iterations: 7, offloadKdf: false),
    );
    return (await store.setup(pass))!;
  }

  group('setup', () {
    testWidgets('encrypts and reports a 32-byte key', (tester) async {
      final prefs = await mockPreferences();
      final ready = await pumpGate(tester, prefs: prefs);

      expect(find.text(enL10n.webSetupTitle), findsOneWidget);
      expect(find.text(enL10n.webSetupBody), findsOneWidget);
      expect(find.text(enL10n.webPassphrase), findsOneWidget);
      expect(find.text(enL10n.webPassphraseConfirm), findsOneWidget);

      await tester.enterText(find.byType(TextField).at(0), passphrase);
      await tester.enterText(find.byType(TextField).at(1), passphrase);
      await tester.tap(find.text(enL10n.webSetupAction));
      await tester.pump();
      await tester.pump();

      expect(ready, hasLength(1));
      expect(ready.single.key, hasLength(32));
      expect(ready.single.sessionOnly, isFalse);
      expect(
        WebKeyStore(
          prefs,
          keyWrap: KeyWrap(iterations: 7, offloadKdf: false),
        ).isConfigured,
        isTrue,
      );
      expect(
        prefs.getKeys().map(prefs.get).whereType<String>().join(),
        isNot(contains(passphrase)),
        reason: 'the passphrase itself must never be persisted',
      );
    });

    testWidgets('rejects a short passphrase without writing', (tester) async {
      final prefs = await mockPreferences();
      final ready = await pumpGate(tester, prefs: prefs);

      await tester.enterText(find.byType(TextField).at(0), 'short');
      await tester.enterText(find.byType(TextField).at(1), 'short');
      await tester.tap(find.text(enL10n.webSetupAction));
      await tester.pumpAndSettle();

      expect(find.text(enL10n.webPassphraseTooShort), findsOneWidget);
      expect(find.text(enL10n.webSetupTitle), findsOneWidget);
      expect(ready, isEmpty);
      expect(prefs.getKeys(), isEmpty);
    });

    testWidgets('ciphertext without an envelope is stranded, not overwritten', (
      tester,
    ) async {
      final key = Uint8List.fromList(List<int>.generate(32, (i) => i + 1));
      final prefs = await mockPreferences(<String, Object>{
        ConversationStore.conversationKey('a'): ConversationCipher(
          key,
        ).encrypt('{"id":"a"}'),
      });
      final ready = await pumpGate(tester, prefs: prefs);

      expect(find.text(enL10n.webEncryptionConflict), findsOneWidget);
      expect(find.text(enL10n.webSetupAction), findsNothing);
      expect(find.text(enL10n.webResetHistory), findsOneWidget);
      expect(ready, isEmpty);
      expect(
        WebKeyStore(
          prefs,
          keyWrap: KeyWrap(iterations: 7, offloadKdf: false),
        ).isConfigured,
        isFalse,
      );
    });

    testWidgets('rejects mismatched passphrases without writing', (
      tester,
    ) async {
      final prefs = await mockPreferences();
      final ready = await pumpGate(tester, prefs: prefs);

      await tester.enterText(find.byType(TextField).at(0), passphrase);
      await tester.enterText(find.byType(TextField).at(1), 'something else');
      await tester.tap(find.text(enL10n.webSetupAction));
      await tester.pumpAndSettle();

      expect(find.text(enL10n.webPassphraseMismatch), findsOneWidget);
      expect(ready, isEmpty);
      expect(prefs.getKeys(), isEmpty);
    });

    testWidgets('session-only continues without writing anything', (
      tester,
    ) async {
      final prefs = await mockPreferences();
      final ready = await pumpGate(tester, prefs: prefs);

      expect(find.text(enL10n.webSessionOnlyWarning), findsOneWidget);
      await tester.tap(find.text(enL10n.webSessionOnly));
      await tester.pumpAndSettle();

      expect(ready, hasLength(1));
      expect(ready.single.key, isNull);
      expect(ready.single.sessionOnly, isTrue);
      expect(prefs.getKeys(), isEmpty);
    });

    testWidgets('a refused write shows persistenceFailed', (tester) async {
      final refusing = _RefusingPreferences(<String, Object>{});
      final ready = await pumpGate(
        tester,
        prefs: refusing,
        loadPreferences: () async => refusing,
      );

      await tester.enterText(find.byType(TextField).at(0), passphrase);
      await tester.enterText(find.byType(TextField).at(1), passphrase);
      await tester.tap(find.text(enL10n.webSetupAction));
      await tester.pumpAndSettle();

      expect(find.text(enL10n.persistenceFailed), findsOneWidget);
      expect(find.text(enL10n.webSetupTitle), findsOneWidget);
      expect(ready, isEmpty);
      expect(refusing.values, isEmpty);
    });
  });

  group('unlock', () {
    testWidgets('unlocks the saved key', (tester) async {
      final prefs = await mockPreferences();
      final dataKey = await configure(prefs);
      await prefs.setString(
        ConversationStore.conversationKey('a'),
        ConversationCipher(dataKey).encrypt(thread('a').encode()),
      );

      final ready = await pumpGate(tester, prefs: prefs);

      expect(find.text(enL10n.webUnlockTitle), findsOneWidget);
      expect(find.text(enL10n.webUnlockBody), findsOneWidget);
      expect(
        find.text(enL10n.recoveryCodeUse),
        findsNothing,
        reason: 'no recovery envelope exists on this device',
      );

      await tester.enterText(find.byType(TextField), passphrase);
      await tester.tap(find.text(enL10n.webUnlockAction));
      await tester.pump();
      await tester.pump();

      expect(ready, hasLength(1));
      expect(ready.single.key, dataKey);
      expect(ready.single.sessionOnly, isFalse);
    });

    testWidgets('a wrong passphrase stays on the unlock screen', (
      tester,
    ) async {
      final prefs = await mockPreferences();
      await configure(prefs);
      final ready = await pumpGate(tester, prefs: prefs);

      await tester.enterText(find.byType(TextField), 'not the passphrase');
      await tester.tap(find.text(enL10n.webUnlockAction));
      await tester.pumpAndSettle();

      expect(find.text(enL10n.webWrongPassphrase), findsOneWidget);
      expect(find.text(enL10n.webUnlockTitle), findsOneWidget);
      expect(ready, isEmpty);
    });

    testWidgets('rejects a key that cannot open saved chats', (tester) async {
      final prefs = await mockPreferences();
      await configure(prefs);
      await prefs.setString(
        ConversationStore.conversationKey('a'),
        ConversationCipher(key()).encrypt(thread('a').encode()),
      );
      final ready = await pumpGate(tester, prefs: prefs);

      await tester.enterText(find.byType(TextField), passphrase);
      await tester.tap(find.text(enL10n.webUnlockAction));
      await tester.pumpAndSettle();

      expect(find.text(enL10n.webWrongPassphrase), findsOneWidget);
      expect(ready, isEmpty);
      expect(
        prefs.getString(ConversationStore.conversationKey('a')),
        isNotNull,
        reason: 'a rejected unlock must not delete or rewrite data',
      );
    });

    testWidgets('session-only unlock leaves saved data untouched', (
      tester,
    ) async {
      final prefs = await mockPreferences();
      await configure(prefs);
      final stored = prefs.getString(WebKeyStore.wrappedKey);
      final ready = await pumpGate(tester, prefs: prefs);

      await tester.tap(find.text(enL10n.webSessionOnly));
      await tester.pumpAndSettle();

      expect(ready, hasLength(1));
      expect(ready.single.key, isNull);
      expect(ready.single.sessionOnly, isTrue);
      expect(prefs.getString(WebKeyStore.wrappedKey), stored);
    });

    testWidgets('a busy derivation disables the actions', (tester) async {
      final prefs = await mockPreferences();
      final ready = await pumpGate(tester, prefs: prefs);

      await tester.enterText(find.byType(TextField).at(0), passphrase);
      await tester.enterText(find.byType(TextField).at(1), passphrase);
      await tester.tap(find.text(enL10n.webSetupAction));
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, enL10n.webSetupAction),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<TextButton>(
              find.widgetWithText(TextButton, enL10n.webSessionOnly),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester.widget<TextField>(find.byType(TextField).first).enabled,
        isFalse,
      );

      // Let the pending operation finish so the test leaves no work behind.
      await tester.pump();
      expect(ready, hasLength(1));
    });
  });

  group('recovery code', () {
    Future<({WebKeyStore store, Uint8List dataKey, String code})>
    configuredWithRecovery(SharedPreferences prefs, KeyWrap keyWrap) async {
      final store = WebKeyStore(prefs, keyWrap: keyWrap);
      final dataKey = (await store.setup(passphrase))!;
      final code = generateRecoveryCode();
      final saved = await RecoveryCodeStore(
        prefs,
      ).saveWrapped(keyWrap.wrap(dataKey, code));
      expect(saved, isTrue);
      return (store: store, dataKey: dataKey, code: code);
    }

    testWidgets('accepts the code and sets a new passphrase', (tester) async {
      final keyWrap = KeyWrap(iterations: 7, offloadKdf: false);
      final prefs = await mockPreferences();
      final configured = await configuredWithRecovery(prefs, keyWrap);
      final dataKey = configured.dataKey;
      final code = configured.code;

      final ready = await pumpGate(tester, prefs: prefs, keyWrap: keyWrap);
      await tester.tap(find.text(enL10n.recoveryCodeUse));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        code,
      );
      await tester.tap(find.text(enL10n.settingsSave));
      await tester.pumpAndSettle();

      expect(find.text(enL10n.webRecoveredSetPassphrase), findsOneWidget);
      await tester.enterText(find.byType(TextField).at(0), newPassphrase);
      await tester.enterText(find.byType(TextField).at(1), newPassphrase);
      await tester.tap(find.text(enL10n.webSetupAction));
      await tester.pump();
      await tester.pump();

      expect(ready, hasLength(1));
      expect(ready.single.key, dataKey);
      expect(ready.single.sessionOnly, isFalse);
      expect(
        await WebKeyStore(prefs, keyWrap: keyWrap).unlock(passphrase),
        isNull,
      );
      expect(
        await WebKeyStore(prefs, keyWrap: keyWrap).unlock(newPassphrase),
        dataKey,
      );
    });

    testWidgets('an invalid code stays in the dialog', (tester) async {
      final keyWrap = KeyWrap(iterations: 7, offloadKdf: false);
      final prefs = await mockPreferences();
      await configuredWithRecovery(prefs, keyWrap);
      final ready = await pumpGate(tester, prefs: prefs, keyWrap: keyWrap);

      await tester.tap(find.text(enL10n.recoveryCodeUse));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        'not-a-recovery-code',
      );
      await tester.tap(find.text(enL10n.settingsSave));
      await tester.pumpAndSettle();

      expect(find.text(enL10n.recoveryCodeInvalid), findsOneWidget);
      expect(find.text(enL10n.webRecoveredSetPassphrase), findsNothing);
      expect(ready, isEmpty);
    });
  });

  testWidgets('reset clears history and switches to setup', (tester) async {
    final keyWrap = KeyWrap(iterations: 7, offloadKdf: false);
    final prefs = await mockPreferences();
    final dataKey = await configure(prefs, keyWrap: keyWrap);
    await RecoveryCodeStore(
      prefs,
    ).saveWrapped(keyWrap.wrap(dataKey, generateRecoveryCode()));
    await prefs.setString(ConversationStore.conversationIdsKey, '["a"]');
    await prefs.setString(ConversationStore.activeIdKey, 'a');
    await prefs.setString(
      ConversationStore.conversationKey('a'),
      ConversationCipher(dataKey).encrypt(thread('a').encode()),
    );
    await prefs.setString(ConversationStore.deletedConversationIdsKey, '["b"]');

    final ready = await pumpGate(tester, prefs: prefs, keyWrap: keyWrap);
    await tester.tap(find.text(enL10n.webResetHistory));
    await tester.pumpAndSettle();
    expect(find.text(enL10n.deleteAllChatsConfirmTitle), findsOneWidget);

    await tester.tap(find.text(enL10n.deleteAllChatsConfirm));
    await tester.pumpAndSettle();

    expect(find.text(enL10n.webSetupTitle), findsOneWidget);
    expect(find.text(enL10n.webUnlockTitle), findsNothing);
    expect(ready, isEmpty);
    expect(prefs.getKeys(), isEmpty);
  });

  testWidgets('a partial reset is reported and stays retryable', (
    tester,
  ) async {
    final keyWrap = KeyWrap(iterations: 7, offloadKdf: false);
    final seed = await mockPreferences();
    final dataKey = await configure(seed, keyWrap: keyWrap);
    final wrapped = seed.getString(WebKeyStore.wrappedKey)!;
    final conversation = ConversationCipher(
      dataKey,
    ).encrypt(thread('a').encode());
    final partial = _PartialResetPreferences(<String, Object>{
      WebKeyStore.wrappedKey: wrapped,
      ConversationStore.conversationIdsKey: '["a"]',
      ConversationStore.conversationKey('a'): conversation,
    });

    final ready = await pumpGate(tester, prefs: partial, keyWrap: keyWrap);
    await tester.tap(find.text(enL10n.webResetHistory));
    await tester.pumpAndSettle();
    await tester.tap(find.text(enL10n.deleteAllChatsConfirm));
    await tester.pumpAndSettle();

    expect(find.text(enL10n.persistenceFailed), findsOneWidget);
    expect(find.text(enL10n.webUnlockTitle), findsOneWidget);
    expect(find.text(enL10n.webSetupTitle), findsNothing);
    expect(ready, isEmpty);
    expect(
      partial.values[ConversationStore.conversationKey('a')],
      conversation,
      reason: 'residual ciphertext must block setup until the reset is retried',
    );
  });

  testWidgets('a preferences load failure can be retried', (tester) async {
    final prefs = await mockPreferences();
    var fail = true;
    final ready = await pumpGate(
      tester,
      prefs: prefs,
      loadPreferences: () async {
        if (fail) throw StateError('preferences unavailable');
        return prefs;
      },
    );

    expect(find.text(enL10n.startupErrorTitle), findsOneWidget);
    expect(find.text(enL10n.retry), findsOneWidget);
    expect(find.text(enL10n.webSetupTitle), findsNothing);
    expect(ready, isEmpty);

    fail = false;
    await tester.tap(find.text(enL10n.retry));
    await tester.pumpAndSettle();

    expect(find.text(enL10n.webSetupTitle), findsOneWidget);
  });
}

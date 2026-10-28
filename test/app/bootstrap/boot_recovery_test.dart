import 'package:chat_ai_app/app/app.dart';
import 'package:chat_ai_app/app/bootstrap/bootstrap.dart';
import 'package:chat_ai_app/app/bootstrap/bootstrap_result.dart';
import 'package:chat_ai_app/app/shell/boot_loader.dart';
import 'package:chat_ai_app/core/data/crypto/conversation_cipher.dart';
import 'package:chat_ai_app/features/chat/data/mappers/conversation_hydration.dart';
import 'package:chat_ai_app/core/data/keys/memory_key_store.dart';
import 'package:chat_ai_app/features/recovery/data/recovery_code_service.dart';
import 'package:chat_ai_app/core/data/crypto/secret_wrap.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/l10n.dart';

Future<BootstrapResult> _plaintextBoot(SharedPreferences prefs) {
  return bootstrapApp(
    loadPreferences: () async => prefs,
    keyStore: MemoryKeyStore(),
    encryptConversations: false,
    decode: (payload) async => decodeHydrationPayload(payload),
  );
}

Future<SharedPreferences> _preferences([
  Map<String, Object> values = const <String, Object>{},
]) async {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a key failure with a stored envelope offers recovery', (
    tester,
  ) async {
    final prefs = await _preferences();
    int calls = 0;

    Future<BootstrapResult> boot() async {
      calls++;
      if (calls == 1) {
        throw const ConversationKeyException('The key cannot open history.');
      }
      return _plaintextBoot(prefs);
    }

    await tester.pumpWidget(
      BootLoader(
        bootstrap: boot,
        hasRecovery: () async => true,
        recover: (_) async => false,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(enL10n.startupErrorTitle), findsOneWidget);
    expect(find.text(enL10n.recoveryCodeUse), findsOneWidget);
    expect(find.text(enL10n.settingsClearAllChats), findsOneWidget);
  });

  testWidgets('the default recovery check reads the stored envelope', (
    tester,
  ) async {
    final prefs = await _preferences(<String, Object>{
      RecoveryCodeStore.wrappedKey: '{"v":1}',
    });

    await tester.pumpWidget(
      BootLoader(
        bootstrap:
            () async => throw const ConversationKeyException('key missing'),
        recover: (_) async => false,
      ),
    );
    await tester.pumpAndSettle();

    expect(prefs.getString(RecoveryCodeStore.wrappedKey), isNotNull);
    expect(find.text(enL10n.recoveryCodeUse), findsOneWidget);
  });

  testWidgets('with no stored envelope the recovery action stays hidden', (
    tester,
  ) async {
    await _preferences();
    int resets = 0;

    await tester.pumpWidget(
      BootLoader(
        bootstrap:
            () async => throw const ConversationKeyException('key missing'),
        recover: (_) async => true,
        reset: () async => resets++,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(enL10n.recoveryCodeUse), findsNothing);
    expect(find.text(enL10n.settingsClearAllChats), findsOneWidget);
    expect(resets, 0);
  });

  testWidgets('a correct code restores the key and retries the boot', (
    tester,
  ) async {
    final prefs = await _preferences();
    final String code = generateRecoveryCode();
    String? submitted;
    int calls = 0;

    Future<BootstrapResult> boot() async {
      calls++;
      if (calls == 1) {
        throw const ConversationKeyException('The key cannot open history.');
      }
      return _plaintextBoot(prefs);
    }

    await tester.pumpWidget(
      BootLoader(
        bootstrap: boot,
        hasRecovery: () async => true,
        recover: (String input) async {
          submitted = input;
          return input == code;
        },
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text(enL10n.recoveryCodeUse));
    await tester.pumpAndSettle();

    expect(find.text(enL10n.recoveryCodeEnterTitle), findsOneWidget);
    await tester.enterText(find.byType(TextField), code);
    await tester.tap(find.text(enL10n.settingsSave));
    await tester.pumpAndSettle();

    expect(submitted, code);
    expect(calls, 2);
    expect(find.byType(MyApp), findsOneWidget);
    expect(find.text(enL10n.startupErrorTitle), findsNothing);
  });

  testWidgets('a wrong code reports the mismatch and touches nothing', (
    tester,
  ) async {
    final prefs = await _preferences(<String, Object>{'sentinel': 'kept'});
    int calls = 0;
    int resets = 0;

    Future<BootstrapResult> boot() async {
      calls++;
      throw const ConversationKeyException('The key cannot open history.');
    }

    await tester.pumpWidget(
      BootLoader(
        bootstrap: boot,
        hasRecovery: () async => true,
        recover: (_) async => false,
        reset: () async => resets++,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text(enL10n.recoveryCodeUse));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), generateRecoveryCode());
    await tester.tap(find.text(enL10n.settingsSave));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text(enL10n.recoveryCodeInvalid), findsOneWidget);
    expect(find.text(enL10n.recoveryCodeEnterTitle), findsOneWidget);
    expect(calls, 1);
    expect(resets, 0);
    expect(prefs.getString('sentinel'), 'kept');
    expect(find.byType(MyApp), findsNothing);
  });

  testWidgets('a throwing recovery attempt is reported as an invalid code', (
    tester,
  ) async {
    int calls = 0;

    await tester.pumpWidget(
      BootLoader(
        bootstrap: () async {
          calls++;
          throw const ConversationKeyException('The key cannot open history.');
        },
        hasRecovery: () async => true,
        recover: (_) async => throw StateError('secure storage locked'),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text(enL10n.recoveryCodeUse));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'ANY-CODE');
    await tester.tap(find.text(enL10n.settingsSave));
    await tester.pumpAndSettle();

    expect(find.text(enL10n.recoveryCodeInvalid), findsOneWidget);
    expect(find.text(enL10n.recoveryCodeEnterTitle), findsOneWidget);
    expect(calls, 1);
    expect(find.byType(MyApp), findsNothing);
  });
}

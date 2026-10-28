import 'package:chat_ai_app/app/app.dart';
import 'package:chat_ai_app/app/bootstrap/bootstrap.dart';
import 'package:chat_ai_app/app/bootstrap/bootstrap_result.dart';
import 'package:chat_ai_app/app/shell/boot_loader.dart';
import 'package:chat_ai_app/app/di/app_overrides.dart';
import 'package:chat_ai_app/core/ai/domain/ai_model.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/ai_providers.dart';
import 'package:chat_ai_app/core/ai/domain/api_config.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/features/chat/domain/ports/conversation_store.dart';
import 'package:chat_ai_app/features/chat/data/datasources/prefs_conversation_store.dart';
import 'package:chat_ai_app/features/chat/data/mappers/conversation_hydration.dart';
import 'package:chat_ai_app/core/domain/ports/key_store.dart';
import 'package:chat_ai_app/core/data/keys/secure_key_store.dart';
import 'package:chat_ai_app/core/data/keys/memory_key_store.dart';
import 'package:chat_ai_app/core/presentation/theme/theme_notifier.dart';
import 'package:chat_ai_app/features/auth/presentation/screens/onboarding_screen.dart';
import 'package:chat_ai_app/features/notifications/domain/entities/reminder_settings.dart';
import 'package:chat_ai_app/features/notifications/domain/ports/reminder_store.dart';
import 'package:chat_ai_app/features/notifications/presentation/providers/reminder_settings_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/l10n.dart';

/// A key store whose read is unavailable but whose bytes are still present.
class _ThrowingReadStore extends MemoryKeyStore {
  _ThrowingReadStore(super.value);

  @override
  Future<String?> read() async => throw StateError('keychain locked');
}

Future<SharedPreferences> _bootPreferences(Map<String, Object> values) async {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

Future<BootstrapResult> _bootstrap(
  SharedPreferences prefs, {
  KeyStore? keyStore,
}) {
  return bootstrapApp(
    loadPreferences: () async => prefs,
    keyStore: keyStore ?? MemoryKeyStore(),
    // The encryption lifecycle has its own suite; these tests pin the
    // plaintext path and its boot behaviors.
    encryptConversations: false,
    decode: (payload) async => decodeHydrationPayload(payload),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('bootstrapApp', () {
    test('repairs wrong-typed preferences instead of crashing', () async {
      final SharedPreferences prefs = await _bootPreferences(<String, Object>{
        BaseUrlNotifier.storageKey: 42,
        SelectedModelNotifier.storageKey: 7,
        ThemeNotifier.storageKey: true,
        ConversationStore.conversationIdsKey: 3,
        ConversationStore.deletedConversationIdsKey: 5,
        '${ConversationStore.conversationKeyPrefix}thread': 9,
        ReminderStore.enabledKey: 'yes',
        ReminderStore.timeKey: 123,
        ReminderStore.hourKey: '8',
        ReminderStore.minuteKey: '30',
        ReminderStore.languageKey: 1,
        ReminderStore.copyKey: true,
        ReminderStore.cleanupKey: 42,
      });

      final BootstrapResult result = await _bootstrap(prefs);

      expect(prefs.get(BaseUrlNotifier.storageKey), isNull);
      expect(prefs.get(SelectedModelNotifier.storageKey), isNull);
      expect(prefs.get(ThemeNotifier.storageKey), isNull);
      expect(prefs.get(ConversationStore.conversationIdsKey), isNull);
      expect(prefs.get(ConversationStore.deletedConversationIdsKey), isNull);
      expect(
        prefs.get('${ConversationStore.conversationKeyPrefix}thread'),
        isNull,
      );
      expect(prefs.get(ReminderStore.enabledKey), isNull);
      expect(prefs.get(ReminderStore.timeKey), isNull);
      expect(prefs.get(ReminderStore.hourKey), isNull);
      expect(prefs.get(ReminderStore.minuteKey), isNull);
      expect(prefs.get(ReminderStore.languageKey), isNull);
      expect(prefs.get(ReminderStore.copyKey), isNull);
      expect(prefs.get(ReminderStore.cleanupKey), isNull);
      expect(result.initialChatSnapshot.conversations, isEmpty);

      final ProviderContainer container = ProviderContainer(
        overrides: <Override>[...appOverrides(), ...result.overrides],
      );
      addTearDown(container.dispose);
      expect(
        container.read(baseUrlProvider),
        ApiConfig.resolvedEnvironmentBaseUrl,
      );
      expect(container.read(selectedModelProvider), AiModel.defaultId);
      expect(container.read(themeProvider), ThemeMode.light);
      final ReminderSettings reminder = container.read(
        reminderSettingsProvider,
      );
      expect(reminder.enabled, isFalse);
      expect(reminder.hour, 9);
      expect(reminder.minute, 0);
    });

    test(
      'a wrong-typed cleanup marker is repaired before providers read it',
      () async {
        final SharedPreferences prefs = await _bootPreferences(<String, Object>{
          ReminderStore.cleanupKey: 42,
        });

        final BootstrapResult result = await _bootstrap(prefs);

        expect(prefs.get(ReminderStore.cleanupKey), isNull);
        final ProviderContainer container = ProviderContainer(
          overrides: <Override>[...appOverrides(), ...result.overrides],
        );
        addTearDown(container.dispose);
        expect(
          container.read(reminderSettingsProvider).enabled,
          isFalse,
          reason: 'the reminder store must be readable after the repair',
        );
      },
    );

    test(
      'a tombstoned chat is excluded from the boot snapshot and loadAll',
      () async {
        const gone = Conversation(
          id: 'gone',
          updatedAtMs: 2,
          messages: <Message>[Message(text: 'deleted', role: MessageRole.user)],
        );
        const keep = Conversation(
          id: 'keep',
          updatedAtMs: 1,
          messages: <Message>[Message(text: 'kept', role: MessageRole.user)],
        );
        final SharedPreferences prefs = await _bootPreferences(<String, Object>{
          ConversationStore.deletedConversationIdsKey: '["gone"]',
          ConversationStore.conversationsKey: Conversation.encodeAll(
            <Conversation>[gone, keep],
          ),
          ConversationStore.conversationKey('keep'): keep.encode(),
        });

        final BootstrapResult result = await _bootstrap(prefs);

        expect(
          result.initialChatSnapshot.conversations.map((c) => c.id),
          isNot(contains('gone')),
          reason: 'the legacy blob must not resurrect a deleted thread',
        );
        expect(
          PrefsConversationStore(prefs).loadAll().map((c) => c.id),
          isNot(contains('gone')),
        );
      },
    );

    test('a failed secure read is surfaced and keeps the legacy key', () async {
      final SharedPreferences prefs = await _bootPreferences(<String, Object>{
        'ai.api_key': 'rv_legacy',
      });
      final _ThrowingReadStore store = _ThrowingReadStore('rv_new');

      final BootstrapResult result = await _bootstrap(prefs, keyStore: store);

      expect(result.initialApiKey, 'rv_legacy');
      expect(result.keyStorageFailed, isTrue);
      expect(store.value, 'rv_new');
      expect(prefs.getString(SecureKeyStore.legacyPreferencesKey), 'rv_legacy');
    });

    test('a recorded removal ignores a residual secure key', () async {
      final SharedPreferences prefs = await _bootPreferences(<String, Object>{
        'ai.api_key': 'rv_legacy',
        SecureKeyStore.clearedPreferencesKey: true,
      });
      final MemoryKeyStore store = MemoryKeyStore('rv_residual');

      final BootstrapResult result = await _bootstrap(prefs, keyStore: store);

      expect(result.initialApiKey, isEmpty);
      expect(result.keyStorageFailed, isFalse);
      expect(store.value, 'rv_residual');
    });

    test('trims the key read from secure storage', () async {
      final SharedPreferences prefs = await _bootPreferences(
        <String, Object>{},
      );
      final MemoryKeyStore store = MemoryKeyStore('  rv_padded  ');

      final BootstrapResult result = await _bootstrap(prefs, keyStore: store);

      expect(result.initialApiKey, 'rv_padded');
      expect(result.keyStorageFailed, isFalse);
    });
  });

  group('BootLoader', () {
    testWidgets('a failed bootstrap shows the error screen and retries', (
      tester,
    ) async {
      final SharedPreferences prefs = await _bootPreferences(
        <String, Object>{},
      );
      int calls = 0;

      Future<BootstrapResult> boot() async {
        calls++;
        if (calls == 1) throw StateError('preferences unavailable');
        return _bootstrap(prefs);
      }

      await tester.pumpWidget(BootLoader(bootstrap: boot));
      await tester.pumpAndSettle();

      expect(find.text(enL10n.startupErrorTitle), findsOneWidget);
      expect(find.text(enL10n.startupErrorBody), findsOneWidget);
      expect(find.text(enL10n.retry), findsOneWidget);
      expect(
        find.text(enL10n.settingsClearAllChats),
        findsNothing,
        reason:
            'only a conversation-key failure may offer the destructive reset',
      );
      expect(find.byType(MyApp), findsNothing);

      await tester.tap(find.text(enL10n.retry));
      await tester.pumpAndSettle();

      expect(calls, 2);
      expect(find.byType(MyApp), findsOneWidget);
      expect(find.byType(OnboardingScreen), findsOneWidget);
    });

    testWidgets('a successful bootstrap builds the app without an error', (
      tester,
    ) async {
      final SharedPreferences prefs = await _bootPreferences(
        <String, Object>{},
      );

      await tester.pumpWidget(BootLoader(bootstrap: () => _bootstrap(prefs)));
      await tester.pumpAndSettle();

      expect(find.text(enL10n.startupErrorTitle), findsNothing);
      expect(find.byType(MyApp), findsOneWidget);
    });
  });
}

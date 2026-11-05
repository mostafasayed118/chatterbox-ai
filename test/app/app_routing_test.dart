import 'dart:typed_data';

import 'package:chat_ai_app/app/app.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/ai_providers.dart';
import 'package:chat_ai_app/core/ai/domain/ai_gateway.dart';
import 'package:chat_ai_app/core/data/crypto/conversation_cipher.dart';
import 'package:chat_ai_app/core/routing/routes.dart';
import 'package:chat_ai_app/features/chat/data/datasources/prefs_conversation_store.dart';
import 'package:chat_ai_app/features/notifications/data/prefs_reminder_store.dart';
import 'package:chat_ai_app/features/notifications/presentation/providers/notification_providers.dart';
import 'package:chat_ai_app/core/data/keys/memory_key_store.dart';
import 'package:chat_ai_app/core/presentation/providers/key_store_providers.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/chat_data_tile.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/web_search_settings_tile.dart';
import 'package:chat_ai_app/features/notifications/presentation/widgets/reminder_settings_tile.dart';
import 'package:chat_ai_app/features/recovery/data/recovery_code_service.dart';
import 'package:chat_ai_app/features/recovery/presentation/providers/recovery_providers.dart';
import 'package:chat_ai_app/features/recovery/presentation/widgets/recovery_code_tile.dart';
import 'package:chat_ai_app/features/settings/presentation/screens/settings_screen.dart';
import 'package:chat_ai_app/features/settings/presentation/widgets/advanced_settings_tile.dart';
import 'package:chat_ai_app/core/data/crypto/secret_wrap.dart';
import 'package:chat_ai_app/core/presentation/providers/storage_providers.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversation_providers.dart';
import 'package:chat_ai_app/core/presentation/theme/theme_notifier.dart';
import 'package:chat_ai_app/features/auth/presentation/screens/onboarding_screen.dart';
import 'package:chat_ai_app/features/chat/presentation/screens/home_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fake_ai_gateway.dart';
import '../helpers/fake_notification_platform.dart';
import '../helpers/l10n.dart';

Future<SharedPreferences> _prefsWith(Map<String, Object> values) async {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pumpApp(
    WidgetTester tester,
    SharedPreferences prefs, {
    AiGateway? gateway,
  }) {
    return tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          sharedPreferencesProvider.overrideWithValue(prefs),
          conversationStoreProvider.overrideWithValue(
            PrefsConversationStore(prefs),
          ),
          keyStoreProvider.overrideWithValue(MemoryKeyStore()),
          if (gateway != null) aiGatewayProvider.overrideWithValue(gateway),
          notificationPlatformProvider.overrideWithValue(
            FakeNotificationPlatform(),
          ),
          reminderStoreProvider.overrideWith(
            (ref) => PrefsReminderStore(ref.watch(sharedPreferencesProvider)),
          ),
        ],
        child: const MyApp(),
      ),
    );
  }

  testWidgets('starts on onboarding until it has been completed', (
    tester,
  ) async {
    final SharedPreferences prefs = await _prefsWith(<String, Object>{});

    await pumpApp(tester, prefs);
    await tester.pump();

    expect(find.byType(OnboardingScreen), findsOneWidget);
    expect(find.byType(HomeScreen), findsNothing);
  });

  testWidgets('starts on the chat once onboarding is completed', (
    tester,
  ) async {
    final SharedPreferences prefs = await _prefsWith(<String, Object>{
      'onboarding.completed': true,
    });

    await pumpApp(
      tester,
      prefs,
      gateway: FakeAiGateway(models: FakeAiGateway.widgetModels),
    );
    await tester.pump();

    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byType(OnboardingScreen), findsNothing);
  });

  testWidgets('the recovery gate replaces the app until a code is saved', (
    tester,
  ) async {
    final SharedPreferences prefs = await _prefsWith(<String, Object>{});
    final ConversationCipher cipher = ConversationCipher(
      Uint8List.fromList(<int>[for (var i = 0; i < 32; i++) i]),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          sharedPreferencesProvider.overrideWithValue(prefs),
          conversationStoreProvider.overrideWithValue(
            PrefsConversationStore(prefs),
          ),
          keyStoreProvider.overrideWithValue(MemoryKeyStore()),
          conversationsEncryptedProvider.overrideWithValue(true),
          recoveryCodeServiceProvider.overrideWithValue(
            RecoveryCodeService(
              cipher: cipher,
              preferences: prefs,
              keyWrap: KeyWrap(iterations: 7, offloadKdf: false),
            ),
          ),
        ],
        child: const MyApp(),
      ),
    );
    await tester.pump();

    expect(find.text(enL10n.recoveryCodeTitle), findsOneWidget);
    expect(find.byType(OnboardingScreen), findsNothing);

    await tester.tap(find.text(enL10n.recoveryCodeSaved));
    await tester.pump();

    expect(find.text(enL10n.recoveryCodeTitle), findsNothing);
    expect(find.byType(OnboardingScreen), findsOneWidget);
  });

  testWidgets('settings puts the destructive chat action last', (tester) async {
    final SharedPreferences prefs = await _prefsWith(<String, Object>{
      'onboarding.completed': true,
    });
    await pumpApp(
      tester,
      prefs,
      gateway: FakeAiGateway(models: FakeAiGateway.widgetModels),
    );
    await tester.pump();

    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .pushNamed(AppRoutes.settings);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final SettingsScreen screen = tester.widget<SettingsScreen>(
      find.byType(SettingsScreen),
    );
    expect(
      screen.extraTiles.map((Widget tile) => tile.runtimeType).toList(),
      <Type>[
        ReminderSettingsTile,
        WebSearchSettingsTile,
        AdvancedSettingsTile,
        RecoveryCodeTile,
        ChatDataTile,
      ],
      reason: 'the destructive action must be the last extra tile',
    );
  });

  group('system bar appearance', () {
    final Finder rootStyle = find.byWidgetPredicate(
      (Widget w) =>
          w is AnnotatedRegion<SystemUiOverlayStyle> &&
          w.value.systemNavigationBarIconBrightness != null,
    );

    testWidgets('light theme uses dark system bar icons', (tester) async {
      final SharedPreferences prefs = await _prefsWith(<String, Object>{});

      await pumpApp(
        tester,
        prefs,
        gateway: FakeAiGateway(models: FakeAiGateway.widgetModels),
      );
      await tester.pump();

      expect(rootStyle, findsOneWidget);
      final SystemUiOverlayStyle style =
          tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(rootStyle).value;
      expect(style.statusBarIconBrightness, Brightness.dark);
      expect(style.systemNavigationBarIconBrightness, Brightness.dark);
      expect(style.statusBarColor, Colors.transparent);
      expect(style.systemNavigationBarColor, Colors.transparent);
    });

    testWidgets('dark theme uses light system bar icons', (tester) async {
      final SharedPreferences prefs = await _prefsWith(<String, Object>{
        ThemeNotifier.storageKey: 'dark',
      });

      await pumpApp(
        tester,
        prefs,
        gateway: FakeAiGateway(models: FakeAiGateway.widgetModels),
      );
      await tester.pump();

      expect(rootStyle, findsOneWidget);
      final SystemUiOverlayStyle style =
          tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(rootStyle).value;
      expect(style.statusBarIconBrightness, Brightness.light);
      expect(style.systemNavigationBarIconBrightness, Brightness.light);
      expect(style.statusBarColor, Colors.transparent);
      expect(style.systemNavigationBarColor, Colors.transparent);
    });
  });
}

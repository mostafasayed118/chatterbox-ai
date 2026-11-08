import 'package:chat_ai_app/app/app.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/ai_providers.dart';
import 'package:chat_ai_app/features/chat/data/datasources/prefs_conversation_store.dart';
import 'package:chat_ai_app/features/notifications/data/platform_notifications.dart';
import 'package:chat_ai_app/features/notifications/data/prefs_reminder_store.dart';
import 'package:chat_ai_app/features/notifications/presentation/providers/notification_providers.dart';
import 'package:chat_ai_app/core/data/keys/memory_key_store.dart';
import 'package:chat_ai_app/core/presentation/providers/key_store_providers.dart';
import 'package:chat_ai_app/core/presentation/providers/storage_providers.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversation_providers.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/persistence_status.dart';
import 'package:chat_ai_app/features/settings/presentation/screens/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_ai_gateway.dart';
import '../../helpers/l10n.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<ProviderContainer> pumpApp(
    WidgetTester tester, {
    bool conversationMigrationFailed = false,
  }) async {
    tester.view.physicalSize = const Size(1000, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues(<String, Object>{
      'onboarding.completed': true,
    });
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        sharedPreferencesProvider.overrideWithValue(prefs),
        conversationStoreProvider.overrideWithValue(
          PrefsConversationStore(prefs),
        ),
        keyStoreProvider.overrideWithValue(MemoryKeyStore()),
        aiGatewayProvider.overrideWithValue(
          FakeAiGateway(models: FakeAiGateway.widgetModels),
        ),
        if (conversationMigrationFailed)
          initialConversationMigrationFailedProvider.overrideWithValue(true),
        notificationPlatformProvider.overrideWithValue(
          FlutterLocalNotificationsPlatform(),
        ),
        reminderStoreProvider.overrideWith(
          (ref) => PrefsReminderStore(ref.watch(sharedPreferencesProvider)),
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const MyApp()),
    );
    await tester.pump();
    await tester.pump();
    return container;
  }

  void reportFailure(ProviderContainer container) {
    container.read(persistenceStatusProvider.notifier).reportFailure();
  }

  testWidgets('reports a failure while the settings route is current', (
    tester,
  ) async {
    final ProviderContainer container = await pumpApp(
      tester,
      conversationMigrationFailed: true,
    );

    await tester.tap(find.byTooltip(enL10n.settingsTitle));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
    // The settings screen no longer renders the banner itself: the text only
    // exists when `app.dart` injects the chat-owned `ChatMigrationTile`.
    expect(find.text(enL10n.settingsEncryptionMigrationFailed), findsOneWidget);

    reportFailure(container);
    await tester.pump();
    await tester.pump();

    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.text(enL10n.persistenceFailed), findsOneWidget);
    expect(container.read(persistenceStatusProvider), 1);
  });

  testWidgets('reports a failure while the model picker is open', (
    tester,
  ) async {
    final ProviderContainer container = await pumpApp(tester);

    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();

    reportFailure(container);
    await tester.pump();
    await tester.pump();

    expect(find.byType(SnackBar), findsOneWidget);
    expect(container.read(persistenceStatusProvider), 1);
  });

  testWidgets('two increments replace the snackbar and keep the count', (
    tester,
  ) async {
    final ProviderContainer container = await pumpApp(tester);

    reportFailure(container);
    await tester.pumpAndSettle();
    reportFailure(container);
    await tester.pumpAndSettle();

    expect(find.byType(SnackBar), findsOneWidget);
    expect(container.read(persistenceStatusProvider), 2);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(
      find.byType(SnackBar),
      findsNothing,
      reason: 'the second report must replace, not queue behind, the first',
    );
  });

  testWidgets('the chat route shows exactly one snackbar', (tester) async {
    final ProviderContainer container = await pumpApp(tester);

    reportFailure(container);
    await tester.pump();
    await tester.pump();

    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.text(enL10n.persistenceFailed), findsOneWidget);
    expect(container.read(persistenceStatusProvider), 1);
  });
}

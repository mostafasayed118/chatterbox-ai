import 'package:chat_ai_app/app/listeners/persistence_failure_listener.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/ai_providers.dart';
import 'package:chat_ai_app/core/presentation/providers/storage_providers.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversation_providers.dart';
import 'package:chat_ai_app/core/presentation/theme/app_theme.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/chat_provider.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/persistence_status.dart';
import 'package:chat_ai_app/features/chat/presentation/screens/home_screen.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../helpers/counting_conversation_store.dart';
import '../../../../helpers/fake_ai_gateway.dart';
import '../../../../helpers/fake_ai_service.dart';
import '../../../../helpers/l10n.dart';

Future<ProviderContainer> _pumpHome(
  WidgetTester tester, {
  required ScriptedConversationStore store,
}) async {
  tester.view.physicalSize = const Size(1000, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  SharedPreferences.setMockInitialValues(<String, Object>{});
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: <Override>[
      sharedPreferencesProvider.overrideWithValue(prefs),
      aiServiceProvider.overrideWithValue(
        FakeAiService(models: FakeAiService.widgetModels),
      ),
      aiGatewayProvider.overrideWithValue(
        FakeAiGateway(models: FakeAiGateway.widgetModels),
      ),
      conversationStoreProvider.overrideWithValue(store),
    ],
  );
  addTearDown(container.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: lightModeTheme,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const PersistenceFailureListener(child: HomeScreen()),
      ),
    ),
  );
  await tester.pump();
  return container;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a failed write shows the persistence snackbar once', (
    WidgetTester tester,
  ) async {
    final store = ScriptedConversationStore(saveResult: false);
    final container = await _pumpHome(tester, store: store);

    await container.read(chatProvider.notifier).clear().done;
    await tester.pump();
    await tester.pump();

    expect(find.text(enL10n.persistenceFailed), findsOneWidget);
    expect(find.byType(SnackBar), findsOneWidget);
    expect(container.read(persistenceStatusProvider), 1);
  });

  testWidgets('a successful write shows no snackbar', (
    WidgetTester tester,
  ) async {
    final store = ScriptedConversationStore();
    final container = await _pumpHome(tester, store: store);

    await container.read(chatProvider.notifier).clear().done;
    await tester.pump();
    await tester.pump();

    expect(find.text(enL10n.persistenceFailed), findsNothing);
    expect(container.read(persistenceStatusProvider), 0);
  });

  testWidgets('two reports keep one visible snackbar and preserve the count', (
    WidgetTester tester,
  ) async {
    final store = ScriptedConversationStore();
    final container = await _pumpHome(tester, store: store);

    container.read(persistenceStatusProvider.notifier).reportFailure();
    await tester.pumpAndSettle();
    container.read(persistenceStatusProvider.notifier).reportFailure();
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
}

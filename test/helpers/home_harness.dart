import 'package:chat_ai_app/core/routing/routes.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/ai_providers.dart';
import 'package:chat_ai_app/features/chat/data/datasources/prefs_conversation_store.dart';
import 'package:chat_ai_app/core/presentation/providers/storage_providers.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversation_providers.dart';
import 'package:chat_ai_app/core/presentation/theme/app_theme.dart';
import 'package:chat_ai_app/features/chat/presentation/screens/home_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_ai_gateway.dart';
import 'l10n.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';

/// Pumps the real [HomeScreen] with in-memory preferences and a fake backend.
///
/// `sharedPreferencesProvider` must be overridden because the API key and
/// base url providers read it while the screen builds.
Future<SharedPreferences> pumpHomeScreen(
  WidgetTester tester, {
  // Below the 840dp two-pane breakpoint: these tests target the chat surface.
  // The tablet shell is covered by adaptive_shell_test.dart.
  Size size = const Size(800, 1200),
  double textScaler = 1,
  Locale? locale,
  FakeAiGateway? gateway,
  List<Override> extraOverrides = const <Override>[],
}) async {
  // The default 800x600 test surface is shorter than any phone, and the
  // empty state of the screen does not fit into it.
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  SharedPreferences.setMockInitialValues(<String, Object>{});
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        sharedPreferencesProvider.overrideWithValue(prefs),
        conversationStoreProvider.overrideWithValue(
          PrefsConversationStore(prefs),
        ),
        aiGatewayProvider.overrideWithValue(gateway ?? FakeAiGateway()),
        ...extraOverrides,
      ],
      child: MaterialApp(
        theme: lightModeTheme,
        darkTheme: darkModeTheme,
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder:
            (BuildContext context, Widget? child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(textScaler)),
              child: child!,
            ),
        routes: <String, WidgetBuilder>{
          AppRoutes.onboarding:
              (_) => const Scaffold(body: Text('onboarding screen')),
          AppRoutes.conversations:
              (_) => const Scaffold(body: Text('conversations screen')),
          AppRoutes.settings:
              (_) => const Scaffold(body: Text('settings screen')),
        },
        home: const HomeScreen(),
      ),
    ),
  );
  return prefs;
}

/// The send button of the composer.
Finder sendButton() => find.byWidgetPredicate(
  (Widget widget) =>
      widget is IconButton && widget.tooltip == enL10n.sendMessage,
);

/// The clear button of the composer.
Finder clearButton() => find.byWidgetPredicate(
  (Widget widget) =>
      widget is IconButton && widget.tooltip == enL10n.clearConversation,
);

/// Types [text] into the composer and taps the send button.
Future<void> sendMessage(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.pump();
  await tester.tap(find.byIcon(Icons.send));
  await tester.pump();
}

/// Lets pending microtasks and one more frame settle.
Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
}

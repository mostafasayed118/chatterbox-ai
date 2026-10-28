import 'dart:async';

import 'package:chat_ai_app/core/ai/presentation/providers/ai_providers.dart';
import 'package:chat_ai_app/core/ai/domain/ai_service.dart';
import 'package:chat_ai_app/features/chat/data/datasources/prefs_conversation_store.dart';
import 'package:chat_ai_app/core/presentation/providers/storage_providers.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversation_providers.dart';
import 'package:chat_ai_app/core/presentation/theme/app_theme.dart';
import 'package:chat_ai_app/core/presentation/theme/theme_notifier.dart';
import 'package:chat_ai_app/features/chat/presentation/screens/home_screen.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../helpers/fake_ai_service.dart';
import '../../../../helpers/home_harness.dart';
import '../../../../helpers/l10n.dart';

void main() {
  group('HomeScreen', () {
    testWidgets('shows the user message before the reply arrives', (
      tester,
    ) async {
      final Completer<AiReply> gate = Completer<AiReply>();
      final FakeAiService fake = FakeAiService(
        models: FakeAiService.widgetModels,
        replyGate: gate,
      );
      await pumpHomeScreen(tester, fake);

      await sendMessage(tester, 'hello there');

      expect(find.text('hello there'), findsOneWidget);
      expect(
        find.text(FakeAiService.defaultReplyContent),
        findsNothing,
        reason: 'the reply must not appear before the backend answered',
      );
    });

    testWidgets('shows the assistant reply once the fake resolved', (
      tester,
    ) async {
      final FakeAiService fake = FakeAiService(
        models: FakeAiService.widgetModels,
      );
      await pumpHomeScreen(tester, fake);

      await sendMessage(tester, 'hello there');
      await settle(tester);

      expect(find.text('hello there'), findsOneWidget);
      expect(find.text(FakeAiService.defaultReplyContent), findsOneWidget);
    });

    testWidgets('disables the send button while a request is in flight', (
      tester,
    ) async {
      final Completer<AiReply> gate = Completer<AiReply>();
      final FakeAiService fake = FakeAiService(
        models: FakeAiService.widgetModels,
        replyGate: gate,
      );
      await pumpHomeScreen(tester, fake);

      await sendMessage(tester, 'hello there');

      expect(
        tester.widget<IconButton>(sendButton()).onPressed,
        isNull,
        reason: 'a second send must not be possible while one is pending',
      );
      expect(
        find.byIcon(Icons.send),
        findsNothing,
        reason: 'the send icon is replaced by the spinner while sending',
      );
      expect(find.byType(CircularProgressIndicator), findsWidgets);

      gate.complete(const AiReply(content: 'the answer'));
      await settle(tester);

      expect(
        tester
            .widget<IconButton>(
              find.ancestor(
                of: find.byIcon(Icons.send),
                matching: find.byType(IconButton),
              ),
            )
            .onPressed,
        isNotNull,
      );
      expect(find.byIcon(Icons.send), findsOneWidget);
    });

    testWidgets('shows the error text when the backend fails', (tester) async {
      final FakeAiService fake = FakeAiService(
        models: FakeAiService.widgetModels,
        error: const AiException(AiErrorType.server, 'the model exploded'),
      );
      await pumpHomeScreen(tester, fake);

      await sendMessage(tester, 'hello there');
      await settle(tester);

      // A provider failure is now rendered from its error CODE, in the user's
      // language, not from the raw English text the backend returned.
      expect(find.text(enL10n.errorServer), findsOneWidget);
    });

    testWidgets('clearing the conversation shows the empty state again', (
      tester,
    ) async {
      final FakeAiService fake = FakeAiService(
        models: FakeAiService.widgetModels,
      );
      await pumpHomeScreen(tester, fake);

      await sendMessage(tester, 'hello there');
      await settle(tester);
      expect(find.text('hello there'), findsOneWidget);

      await tester.tap(clearButton());
      await settle(tester);
      expect(
        find.text(enL10n.clearConversationConfirmTitle),
        findsOneWidget,
        reason: 'clearing is destructive and must be confirmed',
      );

      await tester.tap(find.text(enL10n.clearConversation));
      await settle(tester);

      expect(find.text(enL10n.emptyTitle), findsOneWidget);
      expect(find.text('hello there'), findsNothing);
    });

    testWidgets('the empty state offers prompt chips that fill the composer', (
      tester,
    ) async {
      await pumpHomeScreen(
        tester,
        FakeAiService(models: FakeAiService.widgetModels),
      );

      expect(find.text(enL10n.emptyTitle), findsOneWidget);
      expect(find.text(enL10n.emptyPromptOne), findsOneWidget);
      expect(find.text(enL10n.emptyPromptTwo), findsOneWidget);
      expect(find.text(enL10n.emptyPromptThree), findsOneWidget);

      await tester.tap(find.text(enL10n.emptyPromptOne));
      await tester.pump();

      final TextField field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.text, enL10n.emptyPromptOne);
    });

    testWidgets('shows the theme toggle', (tester) async {
      await pumpHomeScreen(
        tester,
        FakeAiService(models: FakeAiService.widgetModels),
      );

      expect(find.byIcon(Icons.dark_mode_outlined), findsOneWidget);
      expect(find.byTooltip(enL10n.toggleDarkMode), findsOneWidget);
    });

    testWidgets('system + dark OS toggles to light on the first tap', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1000, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

      SharedPreferences.setMockInitialValues(<String, Object>{
        ThemeNotifier.storageKey: 'system',
      });
      final SharedPreferences prefs = await SharedPreferences.getInstance();

      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            sharedPreferencesProvider.overrideWithValue(prefs),
            conversationStoreProvider.overrideWithValue(
              PrefsConversationStore(prefs),
            ),
            aiServiceProvider.overrideWithValue(
              FakeAiService(models: FakeAiService.widgetModels),
            ),
          ],
          child: MaterialApp(
            theme: lightModeTheme,
            darkTheme: darkModeTheme,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const HomeScreen(),
          ),
        ),
      );
      await tester.pump();

      expect(
        find.byIcon(Icons.light_mode_outlined),
        findsOneWidget,
        reason: 'the resolved brightness is dark',
      );

      await tester.tap(find.byIcon(Icons.light_mode_outlined));
      await tester.pump();

      expect(prefs.getString(ThemeNotifier.storageKey), 'light');
      expect(find.byIcon(Icons.dark_mode_outlined), findsOneWidget);
    });
  });
}

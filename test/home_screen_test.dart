import 'dart:async';

import 'package:chat_ai_app/core/ai/ai_service.dart';
import 'package:chat_ai_app/core/utils/app_strings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_ai_service.dart';
import 'helpers/home_harness.dart';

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

      expect(find.text('the model exploded'), findsOneWidget);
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

      expect(find.text(AppStrings.chatEmptyTitle), findsOneWidget);
      expect(find.text('hello there'), findsNothing);
    });

    testWidgets('the empty state offers prompt chips that fill the composer', (
      tester,
    ) async {
      await pumpHomeScreen(
        tester,
        FakeAiService(models: FakeAiService.widgetModels),
      );

      expect(find.text(AppStrings.chatEmptyTitle), findsOneWidget);
      expect(find.text(AppStrings.chatEmptyPrompt), findsOneWidget);
      expect(find.text(AppStrings.chatEmptyPromptTwo), findsOneWidget);
      expect(find.text(AppStrings.chatEmptyPromptThree), findsOneWidget);

      await tester.tap(find.text(AppStrings.chatEmptyPrompt));
      await tester.pump();

      final TextField field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.text, AppStrings.chatEmptyPrompt);
    });

    testWidgets('shows the theme toggle', (tester) async {
      await pumpHomeScreen(
        tester,
        FakeAiService(models: FakeAiService.widgetModels),
      );

      expect(find.byIcon(Icons.dark_mode_outlined), findsOneWidget);
      expect(find.byTooltip(AppStrings.toggleDarkMode), findsOneWidget);
    });
  });
}

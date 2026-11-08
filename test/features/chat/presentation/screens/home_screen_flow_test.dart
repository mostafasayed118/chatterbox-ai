import 'dart:async';

import 'package:chat_ai_app/core/ai/domain/ai_error.dart';
import 'package:chat_ai_app/core/ai/domain/ai_reply.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/web_search_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/fake_ai_gateway.dart';
import '../../../../helpers/home_harness.dart';
import '../../../../helpers/l10n.dart';

void main() {
  group('HomeScreen', () {
    testWidgets('shows the user message before the reply arrives', (
      tester,
    ) async {
      final Completer<AiReply> gate = Completer<AiReply>();
      final FakeAiGateway gateway = FakeAiGateway(
        models: FakeAiGateway.widgetModels,
        replyGate: gate,
      );
      await pumpHomeScreen(tester, gateway: gateway);

      await sendMessage(tester, 'hello there');

      expect(find.text('hello there'), findsOneWidget);
      expect(
        find.text(FakeAiGateway.defaultReplyContent),
        findsNothing,
        reason: 'the reply must not appear before the backend answered',
      );
    });

    testWidgets('shows the assistant reply once the fake resolved', (
      tester,
    ) async {
      final FakeAiGateway gateway = FakeAiGateway(
        models: FakeAiGateway.widgetModels,
      );
      await pumpHomeScreen(tester, gateway: gateway);

      await sendMessage(tester, 'hello there');
      await settle(tester);

      expect(find.text('hello there'), findsOneWidget);
      expect(find.text(FakeAiGateway.defaultReplyContent), findsOneWidget);
    });

    testWidgets('disables the send button while a request is in flight', (
      tester,
    ) async {
      final Completer<AiReply> gate = Completer<AiReply>();
      final FakeAiGateway gateway = FakeAiGateway(
        models: FakeAiGateway.widgetModels,
        replyGate: gate,
      );
      await pumpHomeScreen(tester, gateway: gateway);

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
      final FakeAiGateway gateway = FakeAiGateway(
        models: FakeAiGateway.widgetModels,
        error: const AiErrorException(
          AiError(AiErrorKind.server, message: 'the model exploded'),
        ),
      );
      await pumpHomeScreen(tester, gateway: gateway);

      await sendMessage(tester, 'hello there');
      await settle(tester);

      // A provider failure is now rendered from its error CODE, in the user's
      // language, not from the raw English text the backend returned.
      expect(find.text(enL10n.errorServer), findsOneWidget);
    });

    testWidgets('clearing the conversation shows the empty state again', (
      tester,
    ) async {
      final FakeAiGateway gateway = FakeAiGateway(
        models: FakeAiGateway.widgetModels,
      );
      await pumpHomeScreen(tester, gateway: gateway);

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
      expect(find.text(enL10n.conversationCleared), findsOneWidget);
    });

    testWidgets('the web-search globe needs a key before it toggles', (
      WidgetTester tester,
    ) async {
      final prefs = await pumpHomeScreen(
        tester,
        gateway: FakeAiGateway(models: FakeAiGateway.widgetModels),
      );

      await tester.tap(find.byTooltip(enL10n.webSearch));
      await tester.pump();

      expect(find.text(enL10n.webSearchNeedsKey), findsOneWidget);
      expect(prefs.getBool(WebSearchEnabledNotifier.storageKey), isNull);
    });

    testWidgets('the web-search globe toggles and persists with a key', (
      WidgetTester tester,
    ) async {
      final prefs = await pumpHomeScreen(
        tester,
        gateway: FakeAiGateway(models: FakeAiGateway.widgetModels),
        extraOverrides: <Override>[
          webSearchConfiguredProvider.overrideWithValue(true),
        ],
      );

      expect(find.byTooltip(enL10n.webSearch), findsOneWidget);

      await tester.tap(find.byTooltip(enL10n.webSearch));
      await tester.pump();
      expect(prefs.getBool(WebSearchEnabledNotifier.storageKey), isTrue);

      await tester.tap(find.byTooltip(enL10n.webSearch));
      await tester.pump();
      expect(prefs.getBool(WebSearchEnabledNotifier.storageKey), isFalse);
    });

    testWidgets('the empty state offers prompt chips that fill the composer', (
      tester,
    ) async {
      await pumpHomeScreen(
        tester,
        gateway: FakeAiGateway(models: FakeAiGateway.widgetModels),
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

    testWidgets('the app bar offers new chat and no theme toggle', (
      tester,
    ) async {
      await pumpHomeScreen(
        tester,
        gateway: FakeAiGateway(models: FakeAiGateway.widgetModels),
      );

      expect(find.byTooltip(enL10n.newChat), findsOneWidget);
      expect(find.byIcon(Icons.add_comment_outlined), findsOneWidget);
      // Every remaining action must stay reachable by name, not just by icon:
      // the removed theme toggle was guarded only by forbidden icons.
      expect(find.byTooltip(enL10n.conversationsTitle), findsOneWidget);
      expect(find.byTooltip(enL10n.settingsTitle), findsOneWidget);
      // The theme picker lives in Settings now, and the toggle string is gone
      // from the ARBs entirely, so only the icons can be asserted.
      expect(find.byIcon(Icons.dark_mode_outlined), findsNothing);
      expect(find.byIcon(Icons.light_mode_outlined), findsNothing);
    });

    testWidgets('the app bar title keeps a single ellipsised line', (
      tester,
    ) async {
      await pumpHomeScreen(
        tester,
        gateway: FakeAiGateway(models: FakeAiGateway.widgetModels),
      );

      final Finder titleFinder = find.text(enL10n.homeTitle);
      final Text title = tester.widget<Text>(titleFinder);
      final ThemeData theme = Theme.of(tester.element(titleFinder));
      expect(title.maxLines, 1);
      expect(title.overflow, TextOverflow.ellipsis);
      expect(
        title.style,
        theme.textTheme.titleLarge!.copyWith(
          color: theme.colorScheme.onSurface,
        ),
        reason: 'the home title is a title, not a primary-coloured body line',
      );
    });

    testWidgets('new chat clears the thread and restores the empty state', (
      tester,
    ) async {
      await pumpHomeScreen(
        tester,
        gateway: FakeAiGateway(models: FakeAiGateway.widgetModels),
      );

      await sendMessage(tester, 'hello there');
      await settle(tester);
      expect(find.text('hello there'), findsOneWidget);

      await tester.tap(find.byTooltip(enL10n.newChat));
      await settle(tester);

      expect(find.text('hello there'), findsNothing);
      expect(find.text(enL10n.emptyTitle), findsOneWidget);
      expect(find.byType(ActionChip), findsNWidgets(3));
    });

    testWidgets('the clear icon is error-red only once a thread exists', (
      tester,
    ) async {
      await pumpHomeScreen(
        tester,
        gateway: FakeAiGateway(models: FakeAiGateway.widgetModels),
      );

      final Finder clearIcon = find.byIcon(Icons.cleaning_services_rounded);
      final BuildContext context = tester.element(clearIcon);
      final ColorScheme colors = Theme.of(context).colorScheme;

      expect(
        tester.widget<IconButton>(clearButton()).onPressed,
        isNull,
        reason: 'there is nothing to clear yet',
      );
      expect(
        tester.widget<Icon>(clearIcon).color,
        isNull,
        reason: 'an empty thread must not paint the trash error-red',
      );
      expect(
        IconTheme.of(context).color,
        colors.onSurface.withAlpha((255.0 * 0.38).round()),
        reason: 'a disabled icon keeps the Material disabled tint',
      );

      await sendMessage(tester, 'hello there');
      await settle(tester);

      expect(
        tester.widget<Icon>(clearIcon).color,
        colors.error,
        reason: 'the enabled destructive action is error-coloured',
      );
    });

    testWidgets('the composer hint is locked to one line', (tester) async {
      await pumpHomeScreen(
        tester,
        gateway: FakeAiGateway(models: FakeAiGateway.widgetModels),
      );

      final TextField field = tester.widget<TextField>(find.byType(TextField));
      expect(
        field.decoration!.hintMaxLines,
        1,
        reason: 'a wrapped hint used to clip at 360dp',
      );
    });

    testWidgets('the three starter prompts fit at 360x640', (tester) async {
      await pumpHomeScreen(
        tester,
        gateway: FakeAiGateway(models: FakeAiGateway.widgetModels),
        size: const Size(360, 640),
      );

      final Rect viewport = tester.getRect(find.byType(SingleChildScrollView));
      for (final String prompt in <String>[
        enL10n.emptyPromptOne,
        enL10n.emptyPromptTwo,
        enL10n.emptyPromptThree,
      ]) {
        final Rect chip = tester.getRect(
          find.widgetWithText(ActionChip, prompt),
        );
        expect(
          chip.top,
          greaterThanOrEqualTo(viewport.top),
          reason: '"$prompt" starts below the visible area',
        );
        expect(
          chip.bottom,
          lessThanOrEqualTo(viewport.bottom),
          reason: '"$prompt" is below the fold and needs a scroll',
        );
      }
    });

    testWidgets('the three starter prompts fit at 320x640', (tester) async {
      await pumpHomeScreen(
        tester,
        gateway: FakeAiGateway(models: FakeAiGateway.widgetModels),
        size: const Size(320, 640),
      );

      final Rect viewport = tester.getRect(find.byType(SingleChildScrollView));
      for (final String prompt in <String>[
        enL10n.emptyPromptOne,
        enL10n.emptyPromptTwo,
        enL10n.emptyPromptThree,
      ]) {
        final Rect chip = tester.getRect(
          find.widgetWithText(ActionChip, prompt),
        );
        expect(
          chip.top,
          greaterThanOrEqualTo(viewport.top),
          reason: '"$prompt" starts below the visible area at 320dp',
        );
        expect(
          chip.bottom,
          lessThanOrEqualTo(viewport.bottom),
          reason: '"$prompt" is below the fold at 320dp and needs a scroll',
        );
      }
    });
  });
}

import 'dart:async';

import 'package:chat_ai_app/core/ai/domain/ai_error.dart';
import 'package:chat_ai_app/core/ai/domain/ai_service.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/chat_provider.dart';
import 'package:chat_ai_app/features/chat/domain/entities/chat_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/chat_container.dart';
import '../../../../helpers/fake_ai_gateway.dart';
import '../../../../helpers/fake_ai_service.dart';
import '../../../../helpers/home_harness.dart';
import '../../../../helpers/l10n.dart';

/// Regression tests for defects found by the independent review.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('regression: composer text', () {
    testWidgets(
      'submitting while a request is in flight keeps the typed text',
      (WidgetTester tester) async {
        final Completer<AiReply> gate = Completer<AiReply>();
        final FakeAiGateway gateway = FakeAiGateway(
          models: FakeAiService.widgetModels,
          replyGate: gate,
        );
        await pumpHomeScreen(
          tester,
          FakeAiService(models: FakeAiService.widgetModels),
          gateway: gateway,
        );

        await tester.enterText(find.byType(TextField), 'first');
        await tester.pump();
        await tester.tap(find.byIcon(Icons.send));
        await tester.pump();
        expect(gateway.requests, hasLength(1));

        // The user types a second message and submits it from the keyboard
        // while the first request is still in flight.
        await tester.enterText(find.byType(TextField), 'second');
        await tester.pump();
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await tester.pump();

        // The text must survive: it was never accepted, so it must not be
        // silently destroyed.
        final TextField field = tester.widget<TextField>(
          find.byType(TextField),
        );
        expect(field.controller?.text, 'second');
        // And it must not have produced a second request.
        expect(gateway.requests, hasLength(1));

        gate.complete(const AiReply(content: 'done'));
        await tester.pump();
      },
    );
  });

  group('regression: retry', () {
    testWidgets('a stale error bubble does not offer a Retry button', (
      WidgetTester tester,
    ) async {
      final FakeAiGateway gateway = FakeAiGateway(
        models: FakeAiService.widgetModels,
        error: const AiErrorException(
          AiError(AiErrorKind.server, message: 'boom'),
        ),
      );
      await pumpHomeScreen(
        tester,
        FakeAiService(models: FakeAiService.widgetModels),
        gateway: gateway,
      );

      await sendMessage(tester, 'first');
      await settle(tester);
      expect(find.text(enL10n.errorServer), findsOneWidget);
      expect(find.byIcon(Icons.refresh), findsOneWidget);

      // A later turn succeeds, so the error bubble is no longer the last
      // message and must not be able to delete the newer answer.
      gateway.error = null;
      await sendMessage(tester, 'second');
      await settle(tester);

      expect(find.text(enL10n.errorServer), findsOneWidget);
      expect(find.byIcon(Icons.refresh), findsNothing);
    });

    test('retry removes only the last assistant turn', () async {
      final FakeAiGateway gateway = FakeAiGateway();
      final ProviderContainer container = await buildChatContainer(
        gateway: gateway,
      );

      final ChatNotifier notifier = container.read(chatProvider.notifier);
      await notifier.send('first');
      expect(container.read(chatProvider).messages, hasLength(2));

      await notifier.retry();

      final ChatState state = container.read(chatProvider);
      // The user turn is kept, only the assistant turn is replaced.
      expect(state.messages, hasLength(2));
      expect(state.messages.first.role, MessageRole.user);
      expect(state.messages.first.text, 'first');
      expect(state.messages.last.role, MessageRole.assistant);
      expect(gateway.requests, hasLength(2));
    });
  });

  group('feedback: error actions', () {
    testWidgets('a missing key offers Settings beside Retry, without side '
        'effects', (WidgetTester tester) async {
      final FakeAiGateway gateway = FakeAiGateway(
        models: FakeAiService.widgetModels,
        error: const AiErrorException(
          AiError(AiErrorKind.notConfigured, message: 'no key'),
        ),
      );
      await pumpHomeScreen(
        tester,
        FakeAiService(models: FakeAiService.widgetModels),
        gateway: gateway,
      );

      await sendMessage(tester, 'hello');
      await settle(tester);

      expect(find.text(enL10n.errorNotConfigured), findsOneWidget);
      expect(find.text(enL10n.retry), findsOneWidget);
      expect(find.text(enL10n.openSettings), findsOneWidget);

      final Size target = tester.getSize(
        find.widgetWithText(TextButton, enL10n.openSettings),
      );
      expect(
        target.width,
        greaterThanOrEqualTo(48),
        reason: 'the settings action needs a 48dp target',
      );
      expect(target.height, greaterThanOrEqualTo(48));

      await tester.tap(find.text(enL10n.openSettings));
      await tester.pumpAndSettle();
      expect(find.text('settings screen'), findsOneWidget);

      // Navigating away must not touch the thread.
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
      expect(find.text(enL10n.errorNotConfigured), findsOneWidget);
      expect(find.text(enL10n.retry), findsOneWidget);
      expect(gateway.requests, hasLength(1));
    });

    testWidgets('a rejected key also offers Settings', (
      WidgetTester tester,
    ) async {
      final FakeAiGateway gateway = FakeAiGateway(
        models: FakeAiService.widgetModels,
        error: const AiErrorException(
          AiError(AiErrorKind.unauthorized, message: 'rejected'),
        ),
      );
      await pumpHomeScreen(
        tester,
        FakeAiService(models: FakeAiService.widgetModels),
        gateway: gateway,
      );

      await sendMessage(tester, 'hello');
      await settle(tester);

      expect(find.text(enL10n.errorUnauthorized), findsOneWidget);
      expect(find.text(enL10n.openSettings), findsOneWidget);
    });

    testWidgets('a network failure keeps only Retry', (
      WidgetTester tester,
    ) async {
      final FakeAiGateway gateway = FakeAiGateway(
        models: FakeAiService.widgetModels,
        error: const AiErrorException(
          AiError(AiErrorKind.network, message: 'offline'),
        ),
      );
      await pumpHomeScreen(
        tester,
        FakeAiService(models: FakeAiService.widgetModels),
        gateway: gateway,
      );

      await sendMessage(tester, 'hello');
      await settle(tester);

      expect(find.text(enL10n.errorNetwork), findsOneWidget);
      expect(find.text(enL10n.retry), findsOneWidget);
      expect(
        find.text(enL10n.openSettings),
        findsNothing,
        reason: 'Settings cannot fix a network failure',
      );
    });

    testWidgets('the error actions hold at 320dp and a 2.0 text scale', (
      WidgetTester tester,
    ) async {
      final FakeAiGateway gateway = FakeAiGateway(
        models: FakeAiService.widgetModels,
        error: const AiErrorException(
          AiError(AiErrorKind.unauthorized, message: 'rejected'),
        ),
      );
      await pumpHomeScreen(
        tester,
        FakeAiService(models: FakeAiService.widgetModels),
        gateway: gateway,
        size: const Size(320, 640),
        textScaler: 2,
      );

      await sendMessage(tester, 'hello');
      await settle(tester);

      expect(
        MediaQuery.textScalerOf(
          tester.element(find.text(enL10n.errorUnauthorized)),
        ).scale(10),
        20,
        reason: 'the pump must actually apply the 2.0 text scale',
      );
      expect(tester.takeException(), isNull);
      expect(find.text(enL10n.openSettings), findsOneWidget);
    });
  });
}

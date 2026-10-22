import 'dart:async';

import 'package:chat_ai_app/core/ai/ai_providers.dart';
import 'package:chat_ai_app/core/ai/ai_service.dart';
import 'package:chat_ai_app/features/chat_gemini/model/message.dart';
import 'package:chat_ai_app/features/chat_gemini/providers/chat_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_ai_service.dart';
import '../../helpers/home_harness.dart';
import '../../helpers/l10n.dart';

/// Regression tests for defects found by the independent review.
Future<ProviderContainer> _containerWith(FakeAiService fake) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  return ProviderContainer(
    overrides: <Override>[
      sharedPreferencesProvider.overrideWithValue(prefs),
      aiServiceProvider.overrideWithValue(fake),
    ],
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('regression: composer text', () {
    testWidgets(
      'submitting while a request is in flight keeps the typed text',
      (WidgetTester tester) async {
        final Completer<AiReply> gate = Completer<AiReply>();
        final FakeAiService fake = FakeAiService(
          models: FakeAiService.widgetModels,
          replyGate: gate,
        );
        await pumpHomeScreen(tester, fake);

        await tester.enterText(find.byType(TextField), 'first');
        await tester.pump();
        await tester.tap(find.byIcon(Icons.send));
        await tester.pump();
        expect(fake.calls, hasLength(1));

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
        expect(fake.calls, hasLength(1));

        gate.complete(const AiReply(content: 'done'));
        await tester.pump();
      },
    );
  });

  group('regression: retry', () {
    testWidgets('a stale error bubble does not offer a Retry button', (
      WidgetTester tester,
    ) async {
      final FakeAiService fake = FakeAiService(
        models: FakeAiService.widgetModels,
        error: const AiException(AiErrorType.server, 'boom'),
      );
      await pumpHomeScreen(tester, fake);

      await sendMessage(tester, 'first');
      await settle(tester);
      expect(find.text(enL10n.errorServer), findsOneWidget);
      expect(find.byIcon(Icons.refresh), findsOneWidget);

      // A later turn succeeds, so the error bubble is no longer the last
      // message and must not be able to delete the newer answer.
      fake.error = null;
      await sendMessage(tester, 'second');
      await settle(tester);

      expect(find.text(enL10n.errorServer), findsOneWidget);
      expect(find.byIcon(Icons.refresh), findsNothing);
    });

    test('retry removes only the last assistant turn', () async {
      final FakeAiService fake = FakeAiService();
      final ProviderContainer container = await _containerWith(fake);
      addTearDown(container.dispose);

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
      expect(fake.calls, hasLength(2));
    });
  });
}

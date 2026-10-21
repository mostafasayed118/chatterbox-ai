import 'dart:async';

import 'package:chat_ai_app/core/ai/ai_model.dart';
import 'package:chat_ai_app/core/ai/ai_providers.dart';
import 'package:chat_ai_app/core/ai/ai_service.dart';
import 'package:chat_ai_app/core/utils/app_strings.dart';
import 'package:chat_ai_app/features/chat_gemini/model/message.dart';
import 'package:chat_ai_app/features/chat_gemini/providers/chat_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_ai_service.dart';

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

  group('ChatNotifier', () {
    test('appends the user message and the assistant reply', () async {
      final FakeAiService fake = FakeAiService();
      final ProviderContainer container = await _containerWith(fake);
      addTearDown(container.dispose);

      await container.read(chatProvider.notifier).send('hello');

      final ChatState state = container.read(chatProvider);
      expect(state.messages, hasLength(2));
      expect(state.messages.first.role, MessageRole.user);
      expect(state.messages.first.text, 'hello');
      expect(state.messages.last.role, MessageRole.assistant);
      expect(state.messages.last.text, FakeAiService.defaultReplyContent);
      expect(state.status, ChatStatus.idle);
      expect(state.isSending, isFalse);
    });

    test('an AiException becomes an error message', () async {
      final FakeAiService fake = FakeAiService(
        error: const AiException(AiErrorType.server, 'boom'),
      );
      final ProviderContainer container = await _containerWith(fake);
      addTearDown(container.dispose);

      await container.read(chatProvider.notifier).send('hello');

      final ChatState state = container.read(chatProvider);
      expect(state.messages, hasLength(2));
      expect(state.messages.last.isError, isTrue);
      expect(state.messages.last.status, MessageStatus.error);
      expect(state.messages.last.text, 'boom');
      expect(state.messages.last.error, 'boom');
      expect(state.status, ChatStatus.error);
      expect(state.errorMessage, 'boom');
    });

    test('empty or whitespace only text is a no-op', () async {
      final FakeAiService fake = FakeAiService();
      final ProviderContainer container = await _containerWith(fake);
      addTearDown(container.dispose);

      await container.read(chatProvider.notifier).send('');
      await container.read(chatProvider.notifier).send('   \n\t  ');

      final ChatState state = container.read(chatProvider);
      expect(state.messages, isEmpty);
      expect(state.status, ChatStatus.idle);
      expect(fake.calls, isEmpty);
    });

    test('a second send while sending is ignored', () async {
      final Completer<AiReply> gate = Completer<AiReply>();
      final FakeAiService fake = FakeAiService(replyGate: gate);
      final ProviderContainer container = await _containerWith(fake);
      addTearDown(container.dispose);

      final ChatNotifier notifier = container.read(chatProvider.notifier);
      final Future<void> first = notifier.send('one');
      await notifier.send('two');

      gate.complete(const AiReply(content: 'the answer'));
      await first;

      final ChatState state = container.read(chatProvider);
      expect(state.messages.where((Message m) => m.isUser), hasLength(1));
      expect(state.messages.first.text, 'one');
      expect(fake.calls, hasLength(1));
    });

    test('clear removes every message', () async {
      final FakeAiService fake = FakeAiService();
      final ProviderContainer container = await _containerWith(fake);
      addTearDown(container.dispose);

      await container.read(chatProvider.notifier).send('hello');
      container.read(chatProvider.notifier).clear();

      final ChatState state = container.read(chatProvider);
      expect(state.messages, isEmpty);
      expect(state.status, ChatStatus.idle);
    });

    test('retry drops the failed answer and asks the model again', () async {
      final FakeAiService fake = FakeAiService(
        error: const AiException(AiErrorType.server, 'boom'),
      );
      final ProviderContainer container = await _containerWith(fake);
      addTearDown(container.dispose);

      await container.read(chatProvider.notifier).send('hello');
      expect(container.read(chatProvider).messages.last.isError, isTrue);

      fake.error = null;
      await container.read(chatProvider.notifier).retry();

      final ChatState state = container.read(chatProvider);
      expect(fake.calls, hasLength(2));
      expect(state.messages.last.role, MessageRole.assistant);
      expect(state.messages.last.text, FakeAiService.defaultReplyContent);
      expect(state.messages.last.isError, isFalse);
      expect(state.status, ChatStatus.idle);
      expect(
        state.messages.map((Message m) => m.text),
        isNot(contains('boom')),
        reason: 'the failed answer must not stay in the transcript',
      );
    });

    test(
      'an empty answer with reasoning is reported as a budget problem',
      () async {
        final FakeAiService fake = FakeAiService(
          reply: const AiReply(content: '', reasoning: 'thinking hard'),
        );
        final ProviderContainer container = await _containerWith(fake);
        addTearDown(container.dispose);

        await container.read(chatProvider.notifier).send('hello');

        final ChatState state = container.read(chatProvider);
        expect(state.messages.last.isError, isTrue);
        expect(state.messages.last.text, AppStrings.reasoningBudgetExhausted);
        expect(state.status, ChatStatus.error);
      },
    );

    test('the history keeps the prior turns in order', () async {
      final FakeAiService fake = FakeAiService();
      final ProviderContainer container = await _containerWith(fake);
      addTearDown(container.dispose);

      await container.read(chatProvider.notifier).send('first');
      await container.read(chatProvider.notifier).send('second');

      expect(fake.calls, hasLength(2));
      expect(fake.calls.first.modelId, AiModel.defaultId);
      expect(fake.calls.first.maxTokens, 1024);
      expect(fake.calls.last.history, <AiTurn>[
        const AiTurn(role: 'user', content: 'first'),
        const AiTurn(
          role: 'assistant',
          content: FakeAiService.defaultReplyContent,
        ),
        const AiTurn(role: 'user', content: 'second'),
      ]);
    });

    test('error messages are not sent back to the model', () async {
      final FakeAiService fake = FakeAiService(
        error: const AiException(AiErrorType.server, 'boom'),
      );
      final ProviderContainer container = await _containerWith(fake);
      addTearDown(container.dispose);

      await container.read(chatProvider.notifier).send('first');
      fake.error = null;
      await container.read(chatProvider.notifier).send('second');

      expect(fake.calls.last.history, <AiTurn>[
        const AiTurn(role: 'user', content: 'first'),
        const AiTurn(role: 'user', content: 'second'),
      ]);
    });
  });
}

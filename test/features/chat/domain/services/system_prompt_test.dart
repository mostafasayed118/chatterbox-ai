import 'package:chat_ai_app/core/ai/domain/ai_service.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/system_prompt_provider.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/domain/services/chat_history_window.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/chat_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../helpers/chat_container.dart';
import '../../../../helpers/fake_ai_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Message user(String text) => Message(text: text, role: MessageRole.user);
  Message assistant(String text) =>
      Message(text: text, role: MessageRole.assistant);

  group('ChatHistoryWindow system prompt', () {
    test('a non-empty prompt becomes exactly one leading system turn', () {
      final List<AiTurn> turns = ChatHistoryWindow.build(<Message>[
        user('hello'),
        assistant('hi'),
      ], systemPrompt: 'Be concise.');

      expect(turns, const <AiTurn>[
        AiTurn(role: 'system', content: 'Be concise.'),
        AiTurn(role: 'user', content: 'hello'),
        AiTurn(role: 'assistant', content: 'hi'),
      ]);
      expect(turns.where((AiTurn turn) => turn.role == 'system'), hasLength(1));
    });

    test('the prompt is trimmed before it is sent', () {
      final List<AiTurn> turns = ChatHistoryWindow.build(<Message>[
        user('hello'),
      ], systemPrompt: '  Be concise.  ');

      expect(turns.first, const AiTurn(role: 'system', content: 'Be concise.'));
    });

    test('an empty or whitespace-only prompt adds no system turn', () {
      for (final String prompt in <String>['', '   \n\t ']) {
        final List<AiTurn> turns = ChatHistoryWindow.build(<Message>[
          user('hello'),
        ], systemPrompt: prompt);

        expect(turns.map((AiTurn turn) => turn.role), <String>[
          'user',
        ], reason: 'prompt "$prompt" must behave as unset');
      }
    });
  });

  group('ChatNotifier system prompt', () {
    test('a saved prompt is loaded before the first send', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        SystemPromptNotifier.storageKey: 'Be nice.',
      });
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final FakeAiService fake = FakeAiService();
      final ProviderContainer container = await buildChatContainer(
        fake: fake,
        prefs: prefs,
      );

      await container.read(chatProvider.notifier).send('hello');

      expect(fake.lastHistory, isNotNull);
      expect(
        fake.lastHistory!.first,
        const AiTurn(role: 'system', content: 'Be nice.'),
      );
      expect(
        fake.lastHistory!.skip(1).map((AiTurn turn) => turn.role),
        <String>['user'],
      );
    });

    test('changing the prompt affects only the next request', () async {
      final FakeAiService fake = FakeAiService();
      final ProviderContainer container = await buildChatContainer(fake: fake);

      await container.read(chatProvider.notifier).send('first');
      expect(
        fake.calls.first.history.where((AiTurn turn) => turn.role == 'system'),
        isEmpty,
      );

      expect(
        await container.read(systemPromptProvider.notifier).save('Be nice.'),
        isTrue,
      );
      await container.read(chatProvider.notifier).send('second');

      expect(
        fake.calls.last.history.first,
        const AiTurn(role: 'system', content: 'Be nice.'),
      );
    });
  });
}

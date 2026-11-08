import 'package:chat_ai_app/core/ai/domain/ai_types.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/ai_providers.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/system_prompt_provider.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/chat_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../helpers/chat_container.dart';
import '../../../../helpers/fake_ai_gateway.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<ProviderContainer> containerWithPrompt(String? prompt) async {
    final SharedPreferences prefs = await mockPreferences();
    if (prompt != null) {
      await prefs.setString(SystemPromptNotifier.storageKey, prompt);
    }
    return buildChatContainer(gateway: FakeAiGateway(), prefs: prefs);
  }

  group('ChatNotifier system prompt', () {
    test('a saved prompt is loaded before the first send', () async {
      final ProviderContainer container = await containerWithPrompt('Be nice.');
      final FakeAiGateway gateway =
          container.read(aiGatewayProvider) as FakeAiGateway;

      await container.read(chatProvider.notifier).send('hello');

      final List<AiMessage> messages = gateway.requests.last.messages;
      expect(messages.first, AiMessage.text(AiRole.system, 'Be nice.'));
      expect(
        messages.skip(1).map((AiMessage message) => message.role),
        <AiRole>[AiRole.user],
      );
    });

    test('changing the prompt affects only the next request', () async {
      final ProviderContainer container = await containerWithPrompt(null);
      final FakeAiGateway gateway =
          container.read(aiGatewayProvider) as FakeAiGateway;

      await container.read(chatProvider.notifier).send('first');
      expect(
        gateway.requests.first.messages.where(
          (AiMessage message) => message.role == AiRole.system,
        ),
        isEmpty,
      );

      expect(
        await container.read(systemPromptProvider.notifier).save('Be nice.'),
        isTrue,
      );
      await container.read(chatProvider.notifier).send('second');

      expect(
        gateway.requests.last.messages.first,
        AiMessage.text(AiRole.system, 'Be nice.'),
      );
    });

    test('an empty or whitespace-only prompt adds no system turn', () async {
      for (final String prompt in <String>['', '   \n\t ']) {
        final ProviderContainer container = await containerWithPrompt(prompt);
        final FakeAiGateway gateway =
            container.read(aiGatewayProvider) as FakeAiGateway;

        await container.read(chatProvider.notifier).send('hello');

        expect(
          gateway.requests.last.messages.map((AiMessage m) => m.role),
          isNot(contains(AiRole.system)),
          reason: 'prompt "$prompt" must behave as unset',
        );
      }
    });

    test('the prompt is trimmed before it is sent', () async {
      final ProviderContainer container = await containerWithPrompt(
        '  Be concise.  ',
      );
      final FakeAiGateway gateway =
          container.read(aiGatewayProvider) as FakeAiGateway;

      await container.read(chatProvider.notifier).send('hello');

      expect(
        gateway.requests.last.messages.first,
        AiMessage.text(AiRole.system, 'Be concise.'),
      );
    });
  });
}

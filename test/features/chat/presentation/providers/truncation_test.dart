import 'package:chat_ai_app/core/ai/domain/ai_service.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/features/chat/data/datasources/prefs_conversation_store.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/chat_provider.dart';
import 'package:chat_ai_app/features/chat/domain/entities/chat_state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../helpers/chat_container.dart';
import '../../../../helpers/fake_ai_service.dart';
import '../../../../helpers/home_harness.dart';
import '../../../../helpers/l10n.dart';

Future<(ProviderContainer, SharedPreferences)> _containerWith(
  FakeAiService fake,
) async {
  final SharedPreferences prefs = await mockPreferences();
  final ProviderContainer container = await buildChatContainer(
    fake: fake,
    prefs: prefs,
  );
  return (container, prefs);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('truncated answers', () {
    test('a length finish marks the answer and survives JSON', () async {
      final FakeAiService fake = FakeAiService(
        streamChunks: const <AiStreamEvent>[
          AiStreamEvent(contentDelta: 'cut'),
          AiStreamEvent(contentDelta: ' off', finishReason: 'length'),
          AiStreamEvent(done: true, finishReason: 'length'),
        ],
      );
      final (
        ProviderContainer container,
        SharedPreferences prefs,
      ) = await _containerWith(fake);

      await container.read(chatProvider.notifier).send('hi');

      final ChatState state = container.read(chatProvider);
      final Message answer = state.messages.last;
      expect(answer.text, 'cut off');
      expect(answer.truncated, isTrue);

      final Conversation restored =
          Conversation.fromJson(state.active!.toJson())!;
      expect(restored.messages.last.truncated, isTrue);

      final List<Conversation> saved = PrefsConversationStore(prefs).loadAll();
      expect(saved.single.messages.last.truncated, isTrue);
    });

    test('the last non-null finish reason wins', () async {
      final FakeAiService fake = FakeAiService(
        streamChunks: const <AiStreamEvent>[
          AiStreamEvent(contentDelta: 'answer', finishReason: 'stop'),
          AiStreamEvent(contentDelta: '!', finishReason: 'length'),
          AiStreamEvent(done: true),
        ],
      );
      final (ProviderContainer container, _) = await _containerWith(fake);

      await container.read(chatProvider.notifier).send('hi');

      expect(container.read(chatProvider).messages.last.truncated, isTrue);
    });

    test('a stream that ends without a terminal event is cut off', () async {
      final FakeAiService fake = FakeAiService(
        streamChunks: const <AiStreamEvent>[
          AiStreamEvent(contentDelta: 'half an answer'),
        ],
      );
      final (ProviderContainer container, _) = await _containerWith(fake);

      await container.read(chatProvider.notifier).send('hi');

      final Message answer = container.read(chatProvider).messages.last;
      expect(answer.text, 'half an answer');
      expect(
        answer.truncated,
        isTrue,
        reason: 'no terminal event means the provider was cut off',
      );
    });

    test('a terminal event flagged truncated marks the answer', () async {
      // The pump flags a stream that stopped before the provider's [DONE].
      final FakeAiService fake = FakeAiService(
        streamChunks: const <AiStreamEvent>[
          AiStreamEvent(contentDelta: 'cut'),
          AiStreamEvent(done: true, truncated: true, finishReason: 'stop'),
        ],
      );
      final (ProviderContainer container, _) = await _containerWith(fake);

      await container.read(chatProvider.notifier).send('hi');

      final Message answer = container.read(chatProvider).messages.last;
      expect(answer.text, 'cut');
      expect(answer.truncated, isTrue);
      expect(answer.isError, isFalse);
    });

    test('a normal stop finish leaves truncated false', () async {
      final FakeAiService fake = FakeAiService(
        streamChunks: const <AiStreamEvent>[
          AiStreamEvent(contentDelta: 'complete'),
          AiStreamEvent(done: true, finishReason: 'stop'),
        ],
      );
      final (ProviderContainer container, _) = await _containerWith(fake);

      await container.read(chatProvider.notifier).send('hi');

      final Message answer = container.read(chatProvider).messages.last;
      expect(answer.text, 'complete');
      expect(answer.truncated, isFalse);
    });

    test('a length finish without a DONE flag is still truncated', () async {
      final FakeAiService fake = FakeAiService(
        streamChunks: const <AiStreamEvent>[
          AiStreamEvent(contentDelta: 'cut'),
          AiStreamEvent(done: true, finishReason: 'length'),
        ],
      );
      final (ProviderContainer container, _) = await _containerWith(fake);

      await container.read(chatProvider.notifier).send('hi');

      final Message answer = container.read(chatProvider).messages.last;
      expect(answer.text, 'cut');
      expect(
        answer.truncated,
        isTrue,
        reason: 'the runner must map a length finish to truncation',
      );
    });

    test('the flag is stored only when true and parsed defensively', () {
      const Message plain = Message(text: 'plain', role: MessageRole.assistant);
      const Message cut = Message(
        text: 'cut',
        role: MessageRole.assistant,
        truncated: true,
      );

      const Conversation conversation = Conversation(
        id: 'x',
        updatedAtMs: 1,
        messages: <Message>[plain, cut],
      );
      final Map<String, Object?> json = conversation.toJson();
      final List<Object?> rawMessages = json['messages']! as List<Object?>;
      final Map<Object?, Object?> first =
          rawMessages.first! as Map<Object?, Object?>;
      final Map<Object?, Object?> second =
          rawMessages.last! as Map<Object?, Object?>;
      expect(first.containsKey('truncated'), isFalse);
      expect(second['truncated'], isTrue);

      final Conversation? withInt = Conversation.fromJson(<String, Object?>{
        'id': 'y',
        'updatedAtMs': 1,
        'messages': <Object?>[
          <String, Object?>{'text': 'a', 'role': 'assistant', 'truncated': 1},
        ],
      });
      expect(withInt, isNotNull);
      expect(withInt!.messages.single.truncated, isFalse);

      final Conversation? missing = Conversation.fromJson(<String, Object?>{
        'id': 'z',
        'updatedAtMs': 1,
        'messages': <Object?>[
          <String, Object?>{'text': 'a', 'role': 'assistant'},
        ],
      });
      expect(missing, isNotNull);
      expect(missing!.messages.single.truncated, isFalse);
    });

    test('equality and toString include the flag', () {
      const Message plain = Message(text: 'a', role: MessageRole.assistant);
      const Message cut = Message(
        text: 'a',
        role: MessageRole.assistant,
        truncated: true,
      );

      expect(cut.truncated, isTrue);
      expect(cut, isNot(plain));
      expect(cut.hashCode, isNot(plain.hashCode));
      expect(cut.toString(), contains('truncated'));
      expect(plain.toString(), isNot(contains('truncated')));
    });

    testWidgets('the note renders under a truncated answer only', (
      WidgetTester tester,
    ) async {
      final FakeAiService fake = FakeAiService(
        models: FakeAiService.widgetModels,
        streamChunks: const <AiStreamEvent>[
          AiStreamEvent(contentDelta: 'cut off', finishReason: 'length'),
          AiStreamEvent(done: true, finishReason: 'length'),
        ],
      );
      await pumpHomeScreen(tester, fake);

      await sendMessage(tester, 'hi');
      await settle(tester);

      expect(find.text(enL10n.answerTruncated), findsOneWidget);

      fake.streamChunks = null;
      await sendMessage(tester, 'again');
      await settle(tester);

      expect(
        find.text(enL10n.answerTruncated),
        findsOneWidget,
        reason: 'a complete answer must not show the note',
      );
    });
  });
}

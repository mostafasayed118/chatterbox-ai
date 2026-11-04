import 'dart:async';

import 'package:chat_ai_app/core/ai/domain/advanced_settings.dart';
import 'package:chat_ai_app/core/ai/domain/ai_model.dart';
import 'package:chat_ai_app/core/ai/domain/ai_service.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/advanced_settings_provider.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/system_prompt_provider.dart';
import 'package:chat_ai_app/core/storage/presentation/providers/settings_repository_provider.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/features/chat/domain/ports/conversation_store.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversation_providers.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/chat_provider.dart';
import 'package:chat_ai_app/features/chat/domain/entities/chat_state.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/initial_chat_snapshot.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/persistence_status.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/streaming_answer.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../helpers/chat_container.dart';
import '../../../../helpers/counting_conversation_store.dart';
import '../../../../helpers/fake_ai_service.dart';
import '../../../../helpers/fake_settings_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ChatNotifier', () {
    test('appends the user message and the assistant reply', () async {
      final FakeAiService fake = FakeAiService();
      final ProviderContainer container = await buildChatContainer(fake: fake);

      await container.read(chatProvider.notifier).send('hello');

      final ChatState state = container.read(chatProvider);
      expect(state.messages, hasLength(2));
      expect(state.messages.first.role, MessageRole.user);
      expect(state.messages.first.text, 'hello');
      expect(state.messages.last.role, MessageRole.assistant);
      expect(state.messages.last.text, FakeAiService.defaultReplyContent);
      expect(state.isSending, isFalse);
    });

    test('an AiException becomes an error message', () async {
      final FakeAiService fake = FakeAiService(
        error: const AiException(AiErrorType.server, 'boom'),
      );
      final ProviderContainer container = await buildChatContainer(fake: fake);

      await container.read(chatProvider.notifier).send('hello');

      final ChatState state = container.read(chatProvider);
      expect(state.messages, hasLength(2));
      expect(state.messages.last.isError, isTrue);
      expect(state.messages.last.status, MessageStatus.error);
      expect(state.messages.last.text, 'boom');
      expect(state.messages.last.error, 'boom');
      expect(state.isSending, isFalse);
    });

    test('empty or whitespace only text is a no-op', () async {
      final FakeAiService fake = FakeAiService();
      final ProviderContainer container = await buildChatContainer(fake: fake);

      await container.read(chatProvider.notifier).send('');
      await container.read(chatProvider.notifier).send('   \n\t  ');

      final ChatState state = container.read(chatProvider);
      expect(state.messages, isEmpty);
      expect(state.isSending, isFalse);
      expect(fake.calls, isEmpty);
    });

    test('a second send while sending is ignored', () async {
      final Completer<AiReply> gate = Completer<AiReply>();
      final FakeAiService fake = FakeAiService(replyGate: gate);
      final ProviderContainer container = await buildChatContainer(fake: fake);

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
      final ProviderContainer container = await buildChatContainer(fake: fake);

      await container.read(chatProvider.notifier).send('hello');
      container.read(chatProvider.notifier).clear();

      final ChatState state = container.read(chatProvider);
      expect(state.messages, isEmpty);
      expect(state.isSending, isFalse);
    });

    test('retry drops the failed answer and asks the model again', () async {
      final FakeAiService fake = FakeAiService(
        error: const AiException(AiErrorType.server, 'boom'),
      );
      final ProviderContainer container = await buildChatContainer(fake: fake);

      await container.read(chatProvider.notifier).send('hello');
      expect(container.read(chatProvider).messages.last.isError, isTrue);

      fake.error = null;
      await container.read(chatProvider.notifier).retry();

      final ChatState state = container.read(chatProvider);
      expect(fake.calls, hasLength(2));
      expect(state.messages.last.role, MessageRole.assistant);
      expect(state.messages.last.text, FakeAiService.defaultReplyContent);
      expect(state.messages.last.isError, isFalse);
      expect(state.isSending, isFalse);
      expect(
        state.messages.map((Message m) => m.text),
        isNot(contains('boom')),
        reason: 'the failed answer must not stay in the transcript',
      );
    });

    test('regenerate replaces a successful answer', () async {
      final FakeAiService fake = FakeAiService();
      final ProviderContainer container = await buildChatContainer(fake: fake);
      final ChatNotifier notifier = container.read(chatProvider.notifier);

      await notifier.send('hello');
      fake.reply = const AiReply(content: 'a better answer');
      await notifier.regenerate();

      final ChatState state = container.read(chatProvider);
      expect(fake.calls, hasLength(2));
      expect(
        state.messages.where((Message m) => m.isUser),
        hasLength(1),
        reason: 'regenerate must not duplicate the user turn',
      );
      expect(
        state.messages.where((Message m) => m.role == MessageRole.assistant),
        hasLength(1),
        reason: 'the old answer must be replaced, not appended',
      );
      expect(state.messages.last.text, 'a better answer');
      expect(state.isSending, isFalse);
      expect(fake.calls.last.history, <AiTurn>[
        const AiTurn(role: 'user', content: 'hello'),
      ]);
    });

    test('regenerate replaces a failed answer', () async {
      final FakeAiService fake = FakeAiService(
        error: const AiException(AiErrorType.server, 'boom'),
      );
      final ProviderContainer container = await buildChatContainer(fake: fake);
      final ChatNotifier notifier = container.read(chatProvider.notifier);

      await notifier.send('hello');
      expect(container.read(chatProvider).messages.last.isError, isTrue);

      fake.error = null;
      await notifier.regenerate();

      final ChatState state = container.read(chatProvider);
      expect(fake.calls, hasLength(2));
      expect(state.messages.where((Message m) => m.isUser), hasLength(1));
      expect(state.messages.last.role, MessageRole.assistant);
      expect(state.messages.last.isError, isFalse);
      expect(state.messages.last.text, FakeAiService.defaultReplyContent);
      expect(
        state.messages.map((Message m) => m.text),
        isNot(contains('boom')),
      );
    });

    test('edit replaces the user text and sends exactly one request', () async {
      final FakeAiService fake = FakeAiService();
      final ProviderContainer container = await buildChatContainer(
        fake: fake,
        extraOverrides: <Override>[
          initialChatSnapshotProvider.overrideWithValue((
            conversations: <Conversation>[
              const Conversation(
                id: 'thread',
                messages: <Message>[
                  Message(text: 'first question', role: MessageRole.user),
                ],
                updatedAtMs: 1,
              ),
            ],
            activeId: 'thread',
          )),
        ],
      );
      final ChatNotifier notifier = container.read(chatProvider.notifier);

      await notifier.editLastUserTurn('edited question');

      expect(fake.calls, hasLength(1));
      expect(fake.calls.single.history, <AiTurn>[
        const AiTurn(role: 'user', content: 'edited question'),
      ]);
      final ChatState state = container.read(chatProvider);
      expect(state.messages.first.role, MessageRole.user);
      expect(state.messages.first.text, 'edited question');
      expect(state.messages.where((Message m) => m.isUser), hasLength(1));
      expect(state.messages.last.role, MessageRole.assistant);
      expect(state.messages.last.text, FakeAiService.defaultReplyContent);
      expect(state.isSending, isFalse);
    });

    test(
      'edit replaces the last user turn and drops the turns after it',
      () async {
        final FakeAiService fake = FakeAiService();
        const Conversation seeded = Conversation(
          id: 'thread',
          title: 'first question',
          updatedAtMs: 1,
          messages: <Message>[
            Message(text: 'first question', role: MessageRole.user),
            Message(text: 'first answer', role: MessageRole.assistant),
            Message(text: 'second question', role: MessageRole.user),
            Message(text: 'second answer', role: MessageRole.assistant),
          ],
        );
        final ProviderContainer container = await buildChatContainer(
          fake: fake,
          extraOverrides: <Override>[
            initialChatSnapshotProvider.overrideWithValue((
              conversations: <Conversation>[seeded],
              activeId: 'thread',
            )),
          ],
        );

        await container
            .read(chatProvider.notifier)
            .editLastUserTurn('  edited second question  ');

        expect(fake.calls, hasLength(1), reason: 'exactly one re-send');
        expect(fake.calls.single.history, <AiTurn>[
          const AiTurn(role: 'user', content: 'first question'),
          const AiTurn(role: 'assistant', content: 'first answer'),
          const AiTurn(role: 'user', content: 'edited second question'),
        ]);
        final ChatState state = container.read(chatProvider);
        expect(state.messages.map((Message m) => m.text), <String>[
          'first question',
          'first answer',
          'edited second question',
          FakeAiService.defaultReplyContent,
        ]);
        expect(
          state.messages.where((Message m) => m.role == MessageRole.assistant),
          hasLength(2),
          reason: 'the old answer is replaced by exactly one new answer',
        );
        expect(state.messages.last.role, MessageRole.assistant);
        expect(state.active!.title, 'first question');
        expect(state.isSending, isFalse);
      },
    );

    test(
      'editing the first turn re-derives the title from the new text',
      () async {
        final SharedPreferences prefs = await mockPreferences();
        await prefs.setString(SystemPromptNotifier.storageKey, 'Be brief.');
        final FakeAiService fake = FakeAiService();
        const Conversation seeded = Conversation(
          id: 'thread',
          title: 'first question',
          updatedAtMs: 1,
          messages: <Message>[
            Message(text: 'first question', role: MessageRole.user),
            Message(text: 'first answer', role: MessageRole.assistant),
          ],
        );
        final ProviderContainer container = await buildChatContainer(
          fake: fake,
          prefs: prefs,
          extraOverrides: <Override>[
            initialChatSnapshotProvider.overrideWithValue((
              conversations: <Conversation>[seeded],
              activeId: 'thread',
            )),
          ],
        );

        await container
            .read(chatProvider.notifier)
            .editLastUserTurn('rewritten question');

        expect(fake.calls, hasLength(1));
        expect(fake.calls.single.history, <AiTurn>[
          const AiTurn(role: 'system', content: 'Be brief.'),
          const AiTurn(role: 'user', content: 'rewritten question'),
        ]);
        final ChatState state = container.read(chatProvider);
        expect(state.messages.map((Message m) => m.text), <String>[
          'rewritten question',
          FakeAiService.defaultReplyContent,
        ]);
        expect(
          state.active!.title,
          'rewritten question',
          reason: 'a title derived from the old first turn must not survive',
        );
        expect(state.isSending, isFalse);
      },
    );

    test('an edit while a request is in flight is refused', () async {
      final Completer<AiReply> gate = Completer<AiReply>();
      final FakeAiService fake = FakeAiService(replyGate: gate);
      final ProviderContainer container = await buildChatContainer(fake: fake);
      final ChatNotifier notifier = container.read(chatProvider.notifier);

      final Future<void> first = notifier.send('one');
      await pumpEventQueue();
      await notifier.editLastUserTurn('changed');

      expect(fake.calls, hasLength(1), reason: 'the edit must not re-send');

      gate.complete(const AiReply(content: 'the answer'));
      await first;

      final ChatState state = container.read(chatProvider);
      expect(state.messages.map((Message m) => m.text), <String>[
        'one',
        'the answer',
      ]);
      expect(state.isSending, isFalse);
    });

    test('an edit over the configured input cap is refused', () async {
      final FakeAiService fake = FakeAiService();
      final ProviderContainer container = await buildChatContainer(
        fake: fake,
        extraOverrides: <Override>[
          settingsRepositoryProvider.overrideWithValue(
            FakeSettingsRepository(<String, Object?>{
              AdvancedSettingsNotifier.storageKey:
                  const AdvancedSettings(maxInputChars: 8000).toJson(),
            }),
          ),
          initialChatSnapshotProvider.overrideWithValue((
            conversations: <Conversation>[
              const Conversation(
                id: 'thread',
                messages: <Message>[
                  Message(text: 'first question', role: MessageRole.user),
                ],
                updatedAtMs: 1,
              ),
            ],
            activeId: 'thread',
          )),
        ],
      );

      await container.read(chatProvider.notifier).editLastUserTurn('x' * 8001);

      expect(fake.calls, isEmpty, reason: 'the capped text must not be sent');
      final ChatState state = container.read(chatProvider);
      expect(state.messages.single.text, 'first question');
      expect(state.isSending, isFalse);
    });

    test('regenerate and edit are ignored while a request is active', () async {
      final Completer<AiReply> gate = Completer<AiReply>();
      final FakeAiService fake = FakeAiService(replyGate: gate);
      final ProviderContainer container = await buildChatContainer(fake: fake);
      final ChatNotifier notifier = container.read(chatProvider.notifier);

      final Future<void> first = notifier.send('one');
      await pumpEventQueue();
      await notifier.regenerate();
      await notifier.editLastUserTurn('changed');

      expect(
        fake.calls,
        hasLength(1),
        reason: 'one in-flight request only must reach the provider',
      );

      gate.complete(const AiReply(content: 'the answer'));
      await first;

      final ChatState state = container.read(chatProvider);
      expect(state.messages, hasLength(2));
      expect(state.messages.first.text, 'one');
      expect(state.messages.last.text, 'the answer');
    });

    test(
      'an empty answer with reasoning is reported as a budget problem',
      () async {
        final FakeAiService fake = FakeAiService(
          reply: const AiReply(
            content: '',
            reasoning: 'thinking hard',
            finishReason: 'length',
          ),
        );
        final ProviderContainer container = await buildChatContainer(
          fake: fake,
        );

        await container.read(chatProvider.notifier).send('hello');

        final ChatState state = container.read(chatProvider);
        expect(state.messages.last.isError, isTrue);
        expect(state.messages.last.errorCode, ChatErrorCode.reasoningBudget);
        expect(state.messages.last.text, isEmpty);
        expect(state.isSending, isFalse);
      },
    );

    test('an empty answer with a clean stop is not a budget failure', () async {
      final FakeAiService fake = FakeAiService(
        reply: const AiReply(
          content: '',
          reasoning: 'thinking hard',
          finishReason: 'stop',
        ),
      );
      final ProviderContainer container = await buildChatContainer(fake: fake);

      await container.read(chatProvider.notifier).send('hello');

      final ChatState state = container.read(chatProvider);
      expect(state.messages.last.isError, isTrue);
      expect(state.messages.last.errorCode, ChatErrorCode.unknown);
    });

    test('the history keeps the prior turns in order', () async {
      final FakeAiService fake = FakeAiService();
      final ProviderContainer container = await buildChatContainer(fake: fake);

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
      final ProviderContainer container = await buildChatContainer(fake: fake);

      await container.read(chatProvider.notifier).send('first');
      fake.error = null;
      await container.read(chatProvider.notifier).send('second');

      expect(fake.calls.last.history, <AiTurn>[
        const AiTurn(role: 'user', content: 'first'),
        const AiTurn(role: 'user', content: 'second'),
      ]);
    });
  });

  group('persistence failures are visible', () {
    Future<ProviderContainer> failingContainer(ConversationStore store) {
      return buildChatContainer(
        extraOverrides: <Override>[
          conversationStoreProvider.overrideWithValue(store),
        ],
      );
    }

    test('a failed fire-and-forget write bumps the status counter', () async {
      final store = ScriptedConversationStore(saveResult: false);
      final container = await failingContainer(store);
      expect(container.read(persistenceStatusProvider), 0);

      await container.read(chatProvider.notifier).send('hello');
      await pumpEventQueue();

      expect(
        container.read(persistenceStatusProvider),
        greaterThan(0),
        reason: 'a lost write must not be silent',
      );
    });

    test('clear reports false when the durable write fails', () async {
      final store = ScriptedConversationStore(saveResult: false);
      final container = await failingContainer(store);

      final bool cleared =
          await container.read(chatProvider.notifier).clear().done;

      expect(cleared, isFalse);
      expect(container.read(persistenceStatusProvider), greaterThan(0));
    });

    test('deleteConversation reports false when the write fails', () async {
      final store = ScriptedConversationStore(saveResult: false);
      final container = await failingContainer(store);
      final notifier = container.read(chatProvider.notifier);
      final id = container.read(chatProvider).activeId!;

      final bool deleted = await notifier.deleteConversation(id).done;

      expect(deleted, isFalse);
      expect(container.read(persistenceStatusProvider), greaterThan(0));
    });

    test('overlapping saves report one failure per failed write', () async {
      final store = _GatedFailingStore()..gate = Completer<void>();
      final container = await failingContainer(store);
      final notifier = container.read(chatProvider.notifier);

      final Future<void> sending = notifier.send('hello');
      await pumpEventQueue();
      final ChatWrite cleared = notifier.clear();
      await pumpEventQueue();
      store.gate!.complete();

      await sending;
      expect(await cleared.done, isFalse);
      expect(
        container.read(persistenceStatusProvider),
        1,
        reason: 'one coalesced failed write must surface exactly one report',
      );
    });

    test('deleteAllConversations reports false when the clear fails', () async {
      final store = ScriptedConversationStore(clearResult: false);
      final container = await failingContainer(store);

      final bool cleared =
          await container.read(chatProvider.notifier).deleteAllConversations();

      expect(cleared, isFalse);
      expect(container.read(persistenceStatusProvider), greaterThan(0));
    });

    test('two distinct failed writes report twice', () async {
      final store = ScriptedConversationStore(saveResult: false);
      final container = await failingContainer(store);
      final notifier = container.read(chatProvider.notifier);

      await notifier.clear().done;
      await notifier.clear().done;

      expect(
        container.read(persistenceStatusProvider),
        2,
        reason: 'each failed underlying write needs its own report',
      );
    });
  });

  group('provider disposal', () {
    test('invalidating mid-stream clears the in-flight bubble', () async {
      final StreamController<AiStreamEvent> source =
          StreamController<AiStreamEvent>();
      addTearDown(source.close);
      final FakeAiService fake = FakeAiService(streamController: source);
      final container = await buildChatContainer(fake: fake);
      final notifier = container.read(chatProvider.notifier);

      final Future<void> pending = notifier.send('hi');
      await pumpEventQueue();
      source.add(const AiStreamEvent(contentDelta: 'partial'));
      await pumpEventQueue();
      expect(container.read(streamingAnswerProvider)?.text, 'partial');

      container.invalidate(chatProvider);
      await pumpEventQueue();

      expect(
        container.read(streamingAnswerProvider),
        isNull,
        reason: 'a disposed request must not leave its bubble on screen',
      );

      // A stale notifier must not touch state or ask the provider again.
      await notifier.send('after dispose');
      notifier.clear();
      expect(fake.calls, hasLength(1));
      await pending;
    });
  });
}

/// A store whose coalesced save can be held open and always fails.
class _GatedFailingStore implements ConversationStore {
  Completer<void>? gate;
  int saveCalls = 0;

  @override
  List<Conversation> loadAll() => const <Conversation>[];

  @override
  Future<bool> saveAll(List<Conversation> conversations) async {
    saveCalls++;
    final Completer<void>? held = gate;
    if (held != null) await held.future;
    return false;
  }

  @override
  String? loadActiveId() => null;

  @override
  Future<bool> saveActiveId(String? id) async => true;

  @override
  Future<bool> clear() async => true;

  @override
  Future<bool> migrateToEncrypted() async => true;
}

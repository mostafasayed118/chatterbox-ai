import 'dart:async';

import 'package:chat_ai_app/core/ai/domain/advanced_settings.dart';
import 'package:chat_ai_app/core/ai/domain/ai_error.dart';
import 'package:chat_ai_app/core/ai/domain/ai_model.dart';
import 'package:chat_ai_app/core/ai/domain/ai_reply.dart';
import 'package:chat_ai_app/core/ai/domain/ai_types.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/advanced_settings_provider.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/ai_providers.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/system_prompt_provider.dart';
import 'package:chat_ai_app/core/storage/presentation/providers/settings_repository_provider.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/features/chat/domain/ports/conversation_store.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversation_providers.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversation_repository_provider.dart';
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
import '../../../../helpers/fake_ai_gateway.dart';
import '../../../../helpers/fake_conversation_repository.dart';
import '../../../../helpers/fake_settings_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ChatNotifier', () {
    test('appends the user message and the assistant reply', () async {
      final FakeAiGateway gateway = FakeAiGateway();
      final ProviderContainer container = await buildChatContainer(
        gateway: gateway,
      );

      await container.read(chatProvider.notifier).send('hello');

      final ChatState state = container.read(chatProvider);
      expect(state.messages, hasLength(2));
      expect(state.messages.first.role, MessageRole.user);
      expect(state.messages.first.text, 'hello');
      expect(state.messages.last.role, MessageRole.assistant);
      expect(state.messages.last.text, FakeAiGateway.defaultReplyContent);
      expect(state.isSending, isFalse);
    });

    test('an AiError becomes an error message', () async {
      final FakeAiGateway gateway = FakeAiGateway(
        error: const AiErrorException(
          AiError(AiErrorKind.server, message: 'boom'),
        ),
      );
      final ProviderContainer container = await buildChatContainer(
        gateway: gateway,
      );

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
      final FakeAiGateway gateway = FakeAiGateway();
      final ProviderContainer container = await buildChatContainer(
        gateway: gateway,
      );

      await container.read(chatProvider.notifier).send('');
      await container.read(chatProvider.notifier).send('   \n\t  ');

      final ChatState state = container.read(chatProvider);
      expect(state.messages, isEmpty);
      expect(state.isSending, isFalse);
      expect(gateway.requests, isEmpty);
    });

    test('a second send while sending is ignored', () async {
      final Completer<AiReply> gate = Completer<AiReply>();
      final FakeAiGateway gateway = FakeAiGateway(replyGate: gate);
      final ProviderContainer container = await buildChatContainer(
        gateway: gateway,
      );

      final ChatNotifier notifier = container.read(chatProvider.notifier);
      final Future<void> first = notifier.send('one');
      await notifier.send('two');

      gate.complete(const AiReply(content: 'the answer'));
      await first;

      final ChatState state = container.read(chatProvider);
      expect(state.messages.where((Message m) => m.isUser), hasLength(1));
      expect(state.messages.first.text, 'one');
      expect(gateway.requests, hasLength(1));
    });

    test('clear removes every message', () async {
      final FakeAiGateway gateway = FakeAiGateway();
      final ProviderContainer container = await buildChatContainer(
        gateway: gateway,
      );

      await container.read(chatProvider.notifier).send('hello');
      container.read(chatProvider.notifier).clear();

      final ChatState state = container.read(chatProvider);
      expect(state.messages, isEmpty);
      expect(state.isSending, isFalse);
    });

    test('retry drops the failed answer and asks the model again', () async {
      final FakeAiGateway gateway = FakeAiGateway(
        error: const AiErrorException(
          AiError(AiErrorKind.server, message: 'boom'),
        ),
      );
      final ProviderContainer container = await buildChatContainer(
        gateway: gateway,
      );

      await container.read(chatProvider.notifier).send('hello');
      expect(container.read(chatProvider).messages.last.isError, isTrue);

      gateway.error = null;
      await container.read(chatProvider.notifier).retry();

      final ChatState state = container.read(chatProvider);
      expect(gateway.requests, hasLength(2));
      expect(state.messages.last.role, MessageRole.assistant);
      expect(state.messages.last.text, FakeAiGateway.defaultReplyContent);
      expect(state.messages.last.isError, isFalse);
      expect(state.isSending, isFalse);
      expect(
        state.messages.map((Message m) => m.text),
        isNot(contains('boom')),
        reason: 'the failed answer must not stay in the transcript',
      );
    });

    test('regenerate replaces a successful answer', () async {
      final FakeAiGateway gateway = FakeAiGateway();
      final ProviderContainer container = await buildChatContainer(
        gateway: gateway,
      );
      final ChatNotifier notifier = container.read(chatProvider.notifier);

      await notifier.send('hello');
      gateway.reply = const AiReply(content: 'a better answer');
      await notifier.regenerate();

      final ChatState state = container.read(chatProvider);
      expect(gateway.requests, hasLength(2));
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
      expect(gateway.requests.last.messages, <AiMessage>[
        AiMessage.text(AiRole.user, 'hello'),
      ]);
    });

    test('regenerate replaces a failed answer', () async {
      final FakeAiGateway gateway = FakeAiGateway(
        error: const AiErrorException(
          AiError(AiErrorKind.server, message: 'boom'),
        ),
      );
      final ProviderContainer container = await buildChatContainer(
        gateway: gateway,
      );
      final ChatNotifier notifier = container.read(chatProvider.notifier);

      await notifier.send('hello');
      expect(container.read(chatProvider).messages.last.isError, isTrue);

      gateway.error = null;
      await notifier.regenerate();

      final ChatState state = container.read(chatProvider);
      expect(gateway.requests, hasLength(2));
      expect(state.messages.where((Message m) => m.isUser), hasLength(1));
      expect(state.messages.last.role, MessageRole.assistant);
      expect(state.messages.last.isError, isFalse);
      expect(state.messages.last.text, FakeAiGateway.defaultReplyContent);
      expect(
        state.messages.map((Message m) => m.text),
        isNot(contains('boom')),
      );
    });

    test('edit replaces the user text and sends exactly one request', () async {
      final FakeAiGateway gateway = FakeAiGateway();
      final ProviderContainer container = await buildChatContainer(
        gateway: gateway,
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

      expect(gateway.requests, hasLength(1));
      expect(gateway.requests.single.messages, <AiMessage>[
        AiMessage.text(AiRole.user, 'edited question'),
      ]);
      final ChatState state = container.read(chatProvider);
      expect(state.messages.first.role, MessageRole.user);
      expect(state.messages.first.text, 'edited question');
      expect(state.messages.where((Message m) => m.isUser), hasLength(1));
      expect(state.messages.last.role, MessageRole.assistant);
      expect(state.messages.last.text, FakeAiGateway.defaultReplyContent);
      expect(state.isSending, isFalse);
    });

    test(
      'edit replaces the last user turn and drops the turns after it',
      () async {
        final FakeAiGateway gateway = FakeAiGateway();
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
          gateway: gateway,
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

        expect(gateway.requests, hasLength(1), reason: 'exactly one re-send');
        expect(gateway.requests.single.messages, <AiMessage>[
          AiMessage.text(AiRole.user, 'first question'),
          AiMessage.text(AiRole.assistant, 'first answer'),
          AiMessage.text(AiRole.user, 'edited second question'),
        ]);
        final ChatState state = container.read(chatProvider);
        expect(state.messages.map((Message m) => m.text), <String>[
          'first question',
          'first answer',
          'edited second question',
          FakeAiGateway.defaultReplyContent,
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
        final FakeAiGateway gateway = FakeAiGateway();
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
          gateway: gateway,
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

        expect(gateway.requests, hasLength(1));
        expect(gateway.requests.single.messages, <AiMessage>[
          AiMessage.text(AiRole.system, 'Be brief.'),
          AiMessage.text(AiRole.user, 'rewritten question'),
        ]);
        final ChatState state = container.read(chatProvider);
        expect(state.messages.map((Message m) => m.text), <String>[
          'rewritten question',
          FakeAiGateway.defaultReplyContent,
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
      final FakeAiGateway gateway = FakeAiGateway(replyGate: gate);
      final ProviderContainer container = await buildChatContainer(
        gateway: gateway,
      );
      final ChatNotifier notifier = container.read(chatProvider.notifier);

      final Future<void> first = notifier.send('one');
      await pumpEventQueue();
      await notifier.editLastUserTurn('changed');

      expect(
        gateway.requests,
        hasLength(1),
        reason: 'the edit must not re-send',
      );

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
      final FakeAiGateway gateway = FakeAiGateway();
      final ProviderContainer container = await buildChatContainer(
        gateway: gateway,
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

      expect(
        gateway.requests,
        isEmpty,
        reason: 'the capped text must not be sent',
      );
      final ChatState state = container.read(chatProvider);
      expect(state.messages.single.text, 'first question');
      expect(state.isSending, isFalse);
    });

    test('regenerate and edit are ignored while a request is active', () async {
      final Completer<AiReply> gate = Completer<AiReply>();
      final FakeAiGateway gateway = FakeAiGateway(replyGate: gate);
      final ProviderContainer container = await buildChatContainer(
        gateway: gateway,
      );
      final ChatNotifier notifier = container.read(chatProvider.notifier);

      final Future<void> first = notifier.send('one');
      await pumpEventQueue();
      await notifier.regenerate();
      await notifier.editLastUserTurn('changed');

      expect(
        gateway.requests,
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
        final FakeAiGateway gateway = FakeAiGateway(
          reply: const AiReply(
            content: '',
            reasoning: 'thinking hard',
            finishReason: 'length',
          ),
        );
        final ProviderContainer container = await buildChatContainer(
          gateway: gateway,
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
      final FakeAiGateway gateway = FakeAiGateway(
        reply: const AiReply(
          content: '',
          reasoning: 'thinking hard',
          finishReason: 'stop',
        ),
      );
      final ProviderContainer container = await buildChatContainer(
        gateway: gateway,
      );

      await container.read(chatProvider.notifier).send('hello');

      final ChatState state = container.read(chatProvider);
      expect(state.messages.last.isError, isTrue);
      expect(state.messages.last.errorCode, ChatErrorCode.unknown);
    });

    test('per-chat instructions follow the global prompt', () async {
      final FakeAiGateway gateway = FakeAiGateway();
      final ProviderContainer container = await buildChatContainer(
        gateway: gateway,
      );
      await container.read(systemPromptProvider.notifier).save('Be concise.');
      await container
          .read(chatProvider.notifier)
          .setConversationInstructions('Answer in Arabic.')
          .done;

      await container.read(chatProvider.notifier).send('hello');

      expect(
        gateway.requests.single.messages.first,
        AiMessage.text(AiRole.system, 'Be concise.\n\nAnswer in Arabic.'),
      );
    });

    test('instructions persist and stay scoped to their thread', () async {
      final prefs = await mockPreferences();
      final FakeAiGateway gateway = FakeAiGateway();
      final container = await buildChatContainer(
        gateway: gateway,
        prefs: prefs,
      );
      final firstId = container.read(chatProvider).activeId;
      await container
          .read(chatProvider.notifier)
          .setConversationInstructions('  Only this chat.  ')
          .done;

      final rebuilt = await buildChatContainer(gateway: gateway, prefs: prefs);
      expect(rebuilt.read(chatProvider).activeId, firstId);
      expect(
        rebuilt.read(chatProvider).active!.systemPrompt,
        'Only this chat.',
      );

      rebuilt.read(chatProvider.notifier).newConversation();
      expect(rebuilt.read(chatProvider).active!.systemPrompt, isNull);

      await rebuilt
          .read(chatProvider.notifier)
          .setConversationInstructions('')
          .done;
      expect(rebuilt.read(chatProvider).active!.systemPrompt, isNull);
      final rebuiltAgain = await buildChatContainer(
        gateway: gateway,
        prefs: prefs,
      );
      final first = rebuiltAgain
          .read(chatProvider)
          .conversations
          .firstWhere((Conversation c) => c.id == firstId);
      expect(first.systemPrompt, 'Only this chat.');
    });

    test('the history keeps the prior turns in order', () async {
      final FakeAiGateway gateway = FakeAiGateway();
      final ProviderContainer container = await buildChatContainer(
        gateway: gateway,
      );

      await container.read(chatProvider.notifier).send('first');
      await container.read(chatProvider.notifier).send('second');

      expect(gateway.requests, hasLength(2));
      expect(gateway.requests.first.modelId, AiModel.defaultId);
      expect(
        gateway.requests.first.options.maxTokens,
        const AdvancedSettings().maxTokens,
      );
      expect(gateway.requests.last.messages, <AiMessage>[
        AiMessage.text(AiRole.user, 'first'),
        AiMessage.text(AiRole.assistant, FakeAiGateway.defaultReplyContent),
        AiMessage.text(AiRole.user, 'second'),
      ]);
    });

    test('error messages are not sent back to the model', () async {
      final FakeAiGateway gateway = FakeAiGateway(
        error: const AiErrorException(
          AiError(AiErrorKind.server, message: 'boom'),
        ),
      );
      final ProviderContainer container = await buildChatContainer(
        gateway: gateway,
      );

      await container.read(chatProvider.notifier).send('first');
      gateway.error = null;
      await container.read(chatProvider.notifier).send('second');

      expect(gateway.requests.last.messages, <AiMessage>[
        AiMessage.text(AiRole.user, 'first'),
        AiMessage.text(AiRole.user, 'second'),
      ]);
    });
    test(
      'a missing gateway override leaves a visible error, not a stuck send',
      () async {
        final container = await buildChatContainer(
          extraOverrides: <Override>[
            aiGatewayProvider.overrideWith(
              (ref) => throw UnimplementedError('no gateway in this scope'),
            ),
          ],
        );

        await container.read(chatProvider.notifier).send('hello');

        final ChatState state = container.read(chatProvider);
        expect(state.isSending, isFalse);
        expect(state.messages.last.isError, isTrue);
        expect(state.messages.last.errorCode, ChatErrorCode.unknown);
      },
    );
    test('open loads a stored thread that is not in memory', () async {
      final repository = FakeConversationRepository(0);
      repository.stored['stored'] = const Conversation(
        id: 'stored',
        title: 'Stored',
        updatedAtMs: 5,
        messages: <Message>[
          Message(text: 'stored question', role: MessageRole.user),
          Message(text: 'stored answer', role: MessageRole.assistant),
        ],
      );
      final container = await buildChatContainer(
        extraOverrides: <Override>[
          conversationRepositoryProvider.overrideWithValue(repository),
        ],
      );

      await container.read(chatProvider.notifier).open('stored');

      final ChatState state = container.read(chatProvider);
      expect(state.activeId, 'stored');
      expect(
        state.conversations.any((Conversation c) => c.id == 'stored'),
        isTrue,
      );
      expect(state.messages.map((Message m) => m.text), <String>[
        'stored question',
        'stored answer',
      ]);
    });
  });

  group('persistence failures are visible', () {
    Future<ProviderContainer> failingContainer(ConversationStore store) {
      return buildChatContainer(
        gateway: FakeAiGateway(),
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
      final StreamController<AiEvent> source = StreamController<AiEvent>();
      addTearDown(source.close);
      final FakeAiGateway gateway = FakeAiGateway(streamController: source);
      final container = await buildChatContainer(gateway: gateway);
      final notifier = container.read(chatProvider.notifier);

      final Future<void> pending = notifier.send('hi');
      await pumpEventQueue();
      source.add(const AiDelta(content: 'partial'));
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
      expect(gateway.requests, hasLength(1));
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

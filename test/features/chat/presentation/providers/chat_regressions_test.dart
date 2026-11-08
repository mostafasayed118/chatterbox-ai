import 'dart:async';

import 'package:chat_ai_app/core/ai/domain/ai_reply.dart';
import 'package:chat_ai_app/core/ai/domain/ai_types.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/features/chat/data/datasources/prefs_conversation_store.dart';
import 'package:chat_ai_app/core/presentation/providers/storage_providers.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/chat_provider.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/initial_chat_snapshot.dart';
import 'package:chat_ai_app/features/notifications/domain/ports/reminder_store.dart';
import 'package:chat_ai_app/features/notifications/presentation/providers/notification_providers.dart';
import 'package:chat_ai_app/features/notifications/presentation/providers/reminder_settings_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/chat_container.dart';
import '../../../../helpers/fake_ai_gateway.dart';
import '../../../../helpers/fake_notification_platform.dart';

/// Regression tests for the defects found in the Wave 2 review.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('corrupt history cannot destroy the load', () {
    test('an int in an optional String field is dropped, not fatal', () {
      final decoded = Conversation.decodeAll(
        '[{"id":"a","messages":['
        '{"text":"hi","role":"user","reasoning":123,"error":456},'
        '{"text":"ok","role":"assistant"}]}]',
      );

      expect(decoded, hasLength(1));
      expect(decoded.first.messages, hasLength(2));
      // The bad optional fields became null; the message itself survived.
      expect(decoded.first.messages.first.reasoning, isNull);
      expect(decoded.first.messages.first.error, isNull);
      expect(decoded.first.messages.last.text, 'ok');
    });

    test('a non-numeric timestamp is stable, not re-stamped on load', () {
      final decoded = Conversation.decodeAll(
        '[{"id":"a","updatedAtMs":"yesterday","messages":[]}]',
      );
      expect(decoded, hasLength(1));
      expect(
        decoded.first.updatedAtMs,
        0,
        reason:
            'a corrupt stamp must sort oldest instead of jumping to the top',
      );
    });
  });

  group('an in-flight reply is routed by thread', () {
    test(
      'it lands in the thread that asked, not the newly opened one',
      () async {
        final gate = Completer<AiReply>();
        final gateway = FakeAiGateway(replyGate: gate);
        final container = await buildChatContainer(gateway: gateway);

        final notifier = container.read(chatProvider.notifier);
        final firstId = container.read(chatProvider).activeId!;

        final pending = notifier.send('question');
        await Future<void>.delayed(Duration.zero);

        notifier.newConversation();
        final secondId = container.read(chatProvider).activeId!;
        expect(secondId, isNot(firstId), reason: 'a fresh thread is active');

        gate.complete(const AiReply(content: 'the answer'));
        await pending;

        final state = container.read(chatProvider);
        final first = state.conversations.firstWhere((c) => c.id == firstId);
        expect(first.messages.last.text, 'the answer');
        expect(state.messages, isEmpty, reason: 'the new thread stays empty');
        expect(state.activeId, secondId);
      },
    );

    test(
      'switching to an existing thread mid-flight does not misplace it',
      () async {
        final gateway = FakeAiGateway();
        final container = await buildChatContainer(gateway: gateway);

        final notifier = container.read(chatProvider.notifier);
        final firstId = container.read(chatProvider).activeId!;
        await notifier.send('first question');
        notifier.newConversation();
        final secondId = container.read(chatProvider).activeId!;
        await notifier.send('second question');
        expect(secondId, isNot(firstId));

        // The next call hangs, so we can switch threads while it is in flight.
        final gate = Completer<AiReply>();
        gateway.replyGate = gate;
        final pending = notifier.send('third question');
        await Future<void>.delayed(Duration.zero);
        expect(container.read(chatProvider).isActiveSending, isTrue);

        await notifier.open(firstId);
        expect(container.read(chatProvider).activeId, firstId);
        // The newly active thread is NOT blocked by a request that belongs to
        // another thread...
        expect(container.read(chatProvider).isActiveSending, isFalse);
        // ...but a second concurrent send is still refused.
        expect(container.read(chatProvider).isSending, isTrue);

        gate.complete(const AiReply(content: 'third answer'));
        await pending;

        final state = container.read(chatProvider);
        final second = state.conversations.firstWhere((c) => c.id == secondId);
        expect(second.messages.last.text, 'third answer');
        expect(state.activeId, firstId);
        expect(
          state.messages.first.text,
          'first question',
          reason: 'the first thread keeps its own turns',
        );
        expect(
          state.messages.last.text,
          'Hello from the fake model',
          reason: 'and its own answer',
        );
      },
    );

    test('clearing the thread mid-flight discards the late answer', () async {
      final gate = Completer<AiReply>();
      final gateway = FakeAiGateway(replyGate: gate);
      final container = await buildChatContainer(gateway: gateway);

      final notifier = container.read(chatProvider.notifier);
      final conversationId = container.read(chatProvider).activeId!;

      final pending = notifier.send('question');
      await Future<void>.delayed(Duration.zero);
      expect(container.read(chatProvider).messages, hasLength(1));

      notifier.clear();
      expect(container.read(chatProvider).messages, isEmpty);
      expect(container.read(chatProvider).isSending, isFalse);

      gate.complete(const AiReply(content: 'late answer'));
      await pending;

      final state = container.read(chatProvider);
      expect(state.messages, isEmpty, reason: 'the answer was discarded');
      expect(state.active!.title, isNull, reason: 'the title is cleared too');
      expect(
        PrefsConversationStore(
          container.read(sharedPreferencesProvider),
        ).loadAll().first.messages,
        isEmpty,
        reason: 'and it was not persisted either',
      );
      expect(conversationId, state.activeId);
    });
  });

  group('conversation ordering', () {
    test(
      'the list stays newest-first after a message, not only on reload',
      () async {
        final container = await buildChatContainer(gateway: FakeAiGateway());

        final notifier = container.read(chatProvider.notifier);
        final firstId = container.read(chatProvider).activeId!;
        await notifier.send('older');
        notifier.newConversation();
        final secondId = container.read(chatProvider).activeId!;
        await notifier.send('newer');

        // Touch the older thread again: it must jump to the top.
        await notifier.open(firstId);
        await notifier.send('touched again');

        final state = container.read(chatProvider);
        expect(state.conversations.first.id, firstId);
        expect(state.conversations.last.id, secondId);
        expect(secondId, isNot(firstId));
      },
    );

    test('deleting the active thread activates the newest survivor', () async {
      final container = await buildChatContainer(gateway: FakeAiGateway());

      final notifier = container.read(chatProvider.notifier);
      final oldestId = container.read(chatProvider).activeId!;
      await notifier.send('oldest');
      notifier.newConversation();
      final middleId = container.read(chatProvider).activeId!;
      await notifier.send('middle');
      notifier.newConversation();
      final newestId = container.read(chatProvider).activeId!;
      await notifier.send('newest');

      // Delete the MIDDLE thread while the newest is active: active must not
      // move. Then delete the newest: the middle is gone, so the oldest wins.
      notifier.deleteConversation(middleId);
      expect(container.read(chatProvider).activeId, newestId);

      notifier.deleteConversation(newestId);
      expect(container.read(chatProvider).activeId, oldestId);
      expect(container.read(chatProvider).conversations, hasLength(1));
    });
  });

  group('stop keeps what arrived', () {
    test('a reasoning-only partial is preserved', () async {
      final source = StreamController<AiEvent>();
      addTearDown(source.close);
      final gateway = FakeAiGateway(streamController: source);
      final container = await buildChatContainer(gateway: gateway);
      final notifier = container.read(chatProvider.notifier);

      final Future<void> pending = notifier.send('think');
      await pumpEventQueue();
      source.add(const AiDelta(reasoning: 'because'));
      await pumpEventQueue();

      notifier.stop();
      await pending;
      await pumpEventQueue();

      final messages = container.read(chatProvider).messages;
      expect(messages, hasLength(2));
      expect(messages.last.role, MessageRole.assistant);
      expect(messages.last.reasoning, 'because');
      expect(messages.last.text, isEmpty);
      expect(messages.last.isError, isFalse);
      expect(container.read(chatProvider).isSending, isFalse);
      expect(
        PrefsConversationStore(
          container.read(sharedPreferencesProvider),
        ).loadAll().single.messages.last.reasoning,
        'because',
      );
    });

    test('a whitespace-only partial leaves no blank bubble', () async {
      final source = StreamController<AiEvent>();
      addTearDown(source.close);
      final gateway = FakeAiGateway(streamController: source);
      final container = await buildChatContainer(gateway: gateway);
      final notifier = container.read(chatProvider.notifier);

      final Future<void> pending = notifier.send('hi');
      await pumpEventQueue();
      source.add(const AiDelta(content: '   '));
      await pumpEventQueue();

      notifier.stop();
      await pending;
      await pumpEventQueue();

      final messages = container.read(chatProvider).messages;
      expect(messages, hasLength(1), reason: 'only the user turn remains');
      expect(
        messages.where((m) => m.role == MessageRole.assistant),
        isEmpty,
        reason: 'a blank assistant bubble must never be persisted',
      );
    });
  });

  group('retry needs a user turn', () {
    test('an assistant-only transcript is refused unchanged', () async {
      final gateway = FakeAiGateway();
      final container = await buildChatContainer(
        gateway: gateway,
        extraOverrides: <Override>[
          initialChatSnapshotProvider.overrideWithValue((
            conversations: <Conversation>[
              const Conversation(
                id: 'orphan',
                messages: <Message>[
                  Message(text: 'orphan answer', role: MessageRole.assistant),
                ],
                updatedAtMs: 1,
              ),
            ],
            activeId: 'orphan',
          )),
        ],
      );

      await container.read(chatProvider.notifier).retry();

      expect(
        gateway.requests,
        isEmpty,
        reason: 'there is no question to re-ask',
      );
      final messages = container.read(chatProvider).messages;
      expect(messages, hasLength(1));
      expect(messages.single.text, 'orphan answer');
      expect(container.read(chatProvider).isSending, isFalse);
    });
  });

  group('reminder never claims to be on when it is not', () {
    test('a failed permission cancels any previous reminder', () async {
      final platform = FakeNotificationPlatform(permissionResult: false);
      final container = await buildChatContainer(
        extraOverrides: <Override>[
          notificationPlatformProvider.overrideWithValue(platform),
        ],
      );

      await container.read(reminderSettingsProvider.notifier).setEnabled(true);

      final state = container.read(reminderSettingsProvider);
      expect(state.enabled, isFalse);
      expect(state.permissionDenied, isTrue);
      expect(platform.cancelCalls, greaterThan(0));
      expect(platform.scheduled, isEmpty);
    });

    test('a scheduling failure leaves it disabled', () async {
      final platform = FakeNotificationPlatform(failScheduling: true);
      final container = await buildChatContainer(
        extraOverrides: <Override>[
          notificationPlatformProvider.overrideWithValue(platform),
        ],
      );

      await container.read(reminderSettingsProvider.notifier).setEnabled(true);

      expect(container.read(reminderSettingsProvider).enabled, isFalse);
      expect(
        container
            .read(sharedPreferencesProvider)
            .getBool(ReminderStore.enabledKey),
        isNot(true),
      );
    });

    test('a successful schedule enables it', () async {
      final platform = FakeNotificationPlatform();
      final container = await buildChatContainer(
        extraOverrides: <Override>[
          notificationPlatformProvider.overrideWithValue(platform),
        ],
      );

      await container.read(reminderSettingsProvider.notifier).setEnabled(true);

      expect(container.read(reminderSettingsProvider).enabled, isTrue);
      expect(platform.scheduled, hasLength(1));
      expect(
        platform.scheduled.single.hour,
        9,
        reason: 'the default reminder time reaches the platform',
      );
      expect(platform.scheduled.single.minute, 0);
      expect(
        container
            .read(sharedPreferencesProvider)
            .getBool(ReminderStore.enabledKey),
        isTrue,
        reason: 'the enabled flag is persisted, not only kept in state',
      );
    });
  });
}

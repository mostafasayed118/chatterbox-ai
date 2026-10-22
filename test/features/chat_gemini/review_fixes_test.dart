import 'dart:async';

import 'package:chat_ai_app/core/ai/ai_providers.dart';
import 'package:chat_ai_app/core/ai/ai_service.dart';
import 'package:chat_ai_app/core/storage/conversation.dart';
import 'package:chat_ai_app/core/storage/conversation_store.dart';
import 'package:chat_ai_app/features/chat_gemini/providers/chat_provider.dart';
import 'package:chat_ai_app/features/notifications/notification_service.dart';
import 'package:chat_ai_app/features/notifications/platform_notifications.dart';
import 'package:chat_ai_app/features/notifications/reminder_settings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_ai_service.dart';
import '../notifications/fake_notification_platform.dart';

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

    test('a non-numeric timestamp falls back instead of throwing', () {
      final decoded = Conversation.decodeAll(
        '[{"id":"a","updatedAtMs":"yesterday","messages":[]}]',
      );
      expect(decoded, hasLength(1));
      expect(decoded.first.updatedAtMs, greaterThan(0));
    });
  });

  group('an in-flight reply is routed by thread', () {
    Future<ProviderContainer> containerWith(FakeAiService fake) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();
      return ProviderContainer(
        overrides: <Override>[
          sharedPreferencesProvider.overrideWithValue(prefs),
          aiServiceProvider.overrideWithValue(fake),
        ],
      );
    }

    test(
      'it lands in the thread that asked, not the newly opened one',
      () async {
        final gate = Completer<AiReply>();
        final fake = FakeAiService(replyGate: gate);
        final container = await containerWith(fake);
        addTearDown(container.dispose);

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
        final fake = FakeAiService();
        final container = await containerWith(fake);
        addTearDown(container.dispose);

        final notifier = container.read(chatProvider.notifier);
        final firstId = container.read(chatProvider).activeId!;
        await notifier.send('first question');
        notifier.newConversation();
        final secondId = container.read(chatProvider).activeId!;
        await notifier.send('second question');
        expect(secondId, isNot(firstId));

        // The next call hangs, so we can switch threads while it is in flight.
        final gate = Completer<AiReply>();
        fake.replyGate = gate;
        final pending = notifier.send('third question');
        await Future<void>.delayed(Duration.zero);
        expect(container.read(chatProvider).isActiveSending, isTrue);

        notifier.open(firstId);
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
      final fake = FakeAiService(replyGate: gate);
      final container = await containerWith(fake);
      addTearDown(container.dispose);

      final notifier = container.read(chatProvider.notifier);
      final conversationId = container.read(chatProvider).activeId!;

      final pending = notifier.send('question');
      await Future<void>.delayed(Duration.zero);
      expect(container.read(chatProvider).messages, hasLength(1));

      notifier.clear();
      expect(container.read(chatProvider).messages, isEmpty);
      expect(container.read(chatProvider).status, ChatStatus.idle);

      gate.complete(const AiReply(content: 'late answer'));
      await pending;

      final state = container.read(chatProvider);
      expect(state.messages, isEmpty, reason: 'the answer was discarded');
      expect(state.active!.title, isNull, reason: 'the title is cleared too');
      expect(
        ConversationStore(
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
        SharedPreferences.setMockInitialValues(<String, Object>{});
        final prefs = await SharedPreferences.getInstance();
        final container = ProviderContainer(
          overrides: <Override>[
            sharedPreferencesProvider.overrideWithValue(prefs),
            aiServiceProvider.overrideWithValue(FakeAiService()),
          ],
        );
        addTearDown(container.dispose);

        final notifier = container.read(chatProvider.notifier);
        final firstId = container.read(chatProvider).activeId!;
        await notifier.send('older');
        notifier.newConversation();
        final secondId = container.read(chatProvider).activeId!;
        await notifier.send('newer');

        // Touch the older thread again: it must jump to the top.
        notifier.open(firstId);
        await notifier.send('touched again');

        final state = container.read(chatProvider);
        expect(state.conversations.first.id, firstId);
        expect(state.conversations.last.id, secondId);
        expect(secondId, isNot(firstId));
      },
    );

    test('deleting the active thread activates the newest survivor', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: <Override>[
          sharedPreferencesProvider.overrideWithValue(prefs),
          aiServiceProvider.overrideWithValue(FakeAiService()),
        ],
      );
      addTearDown(container.dispose);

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

  group('reminder never claims to be on when it is not', () {
    Future<ProviderContainer> containerWith(
      FakeNotificationPlatform platform,
    ) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();
      return ProviderContainer(
        overrides: <Override>[
          sharedPreferencesProvider.overrideWithValue(prefs),
          notificationPlatformProvider.overrideWithValue(platform),
        ],
      );
    }

    test('a failed permission cancels any previous reminder', () async {
      final platform = FakeNotificationPlatform(permissionResult: false);
      final container = await containerWith(platform);
      addTearDown(container.dispose);

      await container.read(reminderSettingsProvider.notifier).setEnabled(true);

      final state = container.read(reminderSettingsProvider);
      expect(state.enabled, isFalse);
      expect(state.permissionDenied, isTrue);
      expect(platform.cancelCalls, greaterThan(0));
      expect(platform.scheduled, isEmpty);
    });

    test('a scheduling failure leaves it disabled', () async {
      final platform = FakeNotificationPlatform(throwOnEverything: true);
      final container = await containerWith(platform);
      addTearDown(container.dispose);

      await container.read(reminderSettingsProvider.notifier).setEnabled(true);

      expect(container.read(reminderSettingsProvider).enabled, isFalse);
      expect(
        container
            .read(sharedPreferencesProvider)
            .getBool('notifications.reminder_enabled'),
        isFalse,
      );
    });

    test('a successful schedule enables it', () async {
      final platform = FakeNotificationPlatform();
      final container = await containerWith(platform);
      addTearDown(container.dispose);

      await container.read(reminderSettingsProvider.notifier).setEnabled(true);

      expect(container.read(reminderSettingsProvider).enabled, isTrue);
      expect(platform.scheduled, hasLength(1));
      expect(NotificationService(platform: platform).isSupported, isTrue);
    });
  });
}

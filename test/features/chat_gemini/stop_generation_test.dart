import 'dart:async';

import 'package:chat_ai_app/core/ai/ai_providers.dart';
import 'package:chat_ai_app/core/ai/ai_service.dart';
import 'package:chat_ai_app/core/storage/conversation.dart';
import 'package:chat_ai_app/core/storage/conversation_store.dart';
import 'package:chat_ai_app/features/chat_gemini/model/message.dart';
import 'package:chat_ai_app/features/chat_gemini/providers/chat_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_ai_service.dart';
import '../../helpers/home_harness.dart';
import '../../helpers/l10n.dart';

/// Counts how many times the chat layer wrote the transcript to disk.
class _CountingStore extends ConversationStore {
  _CountingStore(super.preferences);

  int saves = 0;

  @override
  Future<void> saveAll(List<Conversation> conversations) {
    saves++;
    return super.saveAll(conversations);
  }
}

Future<(ProviderContainer, _CountingStore)> _containerWith(
  FakeAiService fake,
) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  final _CountingStore store = _CountingStore(prefs);
  final ProviderContainer container = ProviderContainer(
    overrides: <Override>[
      sharedPreferencesProvider.overrideWithValue(prefs),
      conversationStoreProvider.overrideWithValue(store),
      aiServiceProvider.overrideWithValue(fake),
    ],
  );
  addTearDown(container.dispose);
  return (container, store);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ChatNotifier.stop', () {
    test('keeps the partial answer, goes idle and persists once', () async {
      final StreamController<AiStreamEvent> source =
          StreamController<AiStreamEvent>();
      addTearDown(source.close);
      final FakeAiService fake = FakeAiService(streamController: source);
      final (
        ProviderContainer container,
        _CountingStore store,
      ) = await _containerWith(fake);
      final ChatNotifier notifier = container.read(chatProvider.notifier);

      final Future<void> sending = notifier.send('hi');
      await pumpEventQueue();
      expect(container.read(chatProvider).status, ChatStatus.sending);

      source.add(const AiStreamEvent(contentDelta: 'partial answer'));
      await pumpEventQueue();
      expect(container.read(chatProvider).messages.last.text, 'partial answer');

      final int savesBeforeStop = store.saves;
      notifier.stop();
      await sending;
      await pumpEventQueue();

      final ChatState state = container.read(chatProvider);
      expect(state.status, ChatStatus.idle);
      expect(state.isSending, isFalse);
      expect(state.sendingConversationId, isNull);
      expect(state.messages.last.text, 'partial answer');
      expect(state.messages.last.isError, isFalse);
      expect(state.messages.last.status, MessageStatus.sent);
      expect(store.saves, savesBeforeStop + 1);
      expect(
        source.hasListener,
        isFalse,
        reason: 'stopping must cancel the underlying stream',
      );

      final List<Conversation> saved = store.loadAll();
      expect(saved.single.messages.last.text, 'partial answer');
    });

    test('with nothing streaming is a no-op', () async {
      final FakeAiService fake = FakeAiService();
      final (
        ProviderContainer container,
        _CountingStore store,
      ) = await _containerWith(fake);
      final ChatState before = container.read(chatProvider);
      final int savesBefore = store.saves;

      container.read(chatProvider.notifier).stop();
      await pumpEventQueue();

      expect(container.read(chatProvider), before);
      expect(store.saves, savesBefore);
    });

    test('a normal send works again after stop', () async {
      final StreamController<AiStreamEvent> source =
          StreamController<AiStreamEvent>();
      addTearDown(source.close);
      final FakeAiService fake = FakeAiService(streamController: source);
      final (ProviderContainer container, _) = await _containerWith(fake);
      final ChatNotifier notifier = container.read(chatProvider.notifier);

      final Future<void> first = notifier.send('first');
      await pumpEventQueue();
      source.add(const AiStreamEvent(contentDelta: 'half'));
      await pumpEventQueue();
      notifier.stop();
      await first;

      fake.streamController = null;
      fake.reply = const AiReply(content: 'fresh answer');
      await notifier.send('second');

      final ChatState state = container.read(chatProvider);
      expect(state.status, ChatStatus.idle);
      expect(state.isSending, isFalse);
      expect(state.messages.map((Message m) => m.text), <String>[
        'first',
        'half',
        'second',
        'fresh answer',
      ]);
    });
  });

  group('HomeScreen stop control', () {
    testWidgets('is visible only while the active answer streams', (
      WidgetTester tester,
    ) async {
      final StreamController<AiStreamEvent> source =
          StreamController<AiStreamEvent>();
      addTearDown(source.close);
      final FakeAiService fake = FakeAiService(
        models: FakeAiService.widgetModels,
        streamController: source,
      );
      await pumpHomeScreen(tester, fake);

      final Finder stop = find.byWidgetPredicate(
        (Widget widget) =>
            widget is IconButton && widget.tooltip == enL10n.stopGenerating,
      );
      expect(stop, findsNothing);

      await tester.enterText(find.byType(TextField), 'hi');
      await tester.pump();
      await tester.tap(find.byIcon(Icons.send));
      await tester.pump();

      expect(stop, findsOneWidget);
      expect(find.byIcon(Icons.stop_circle_outlined), findsOneWidget);
      final Size stopSize = tester.getSize(stop);
      expect(stopSize.width, greaterThanOrEqualTo(48));
      expect(stopSize.height, greaterThanOrEqualTo(48));

      await tester.tap(stop);
      await tester.pump();

      expect(stop, findsNothing);
      expect(find.byIcon(Icons.send), findsOneWidget);
    });
  });
}

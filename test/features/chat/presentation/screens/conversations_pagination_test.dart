import 'package:chat_ai_app/features/chat/data/datasources/prefs_conversation_store.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversation_repository_provider.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversations_page_provider.dart';
import 'package:chat_ai_app/features/chat/presentation/screens/conversations_screen.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/conversation_parts.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/chat_container.dart';
import '../../../../helpers/fake_conversation_repository.dart';

Future<ProviderContainer> _seededContainer(
  FakeConversationRepository repository,
) async {
  final prefs = await mockPreferences();
  await PrefsConversationStore(prefs).saveAll(<Conversation>[
    for (var i = 0; i < repository.total; i++)
      Conversation(
        id: 'c$i',
        title: 'Thread $i',
        updatedAtMs: repository.total - i,
        messages: <Message>[
          Message(text: 'question $i', role: MessageRole.user),
          Message(text: 'answer $i', role: MessageRole.assistant),
        ],
      ),
  ]);
  return buildChatContainer(
    prefs: prefs,
    extraOverrides: <Override>[
      conversationRepositoryProvider.overrideWithValue(repository),
    ],
  );
}

Future<void> _pumpScreen(
  WidgetTester tester,
  ProviderContainer container,
) async {
  tester.view.physicalSize = const Size(400, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ConversationsScreen(),
      ),
    ),
  );
  // First frame, then the post-frame refresh and the async first page.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 10));
  await tester.pump(const Duration(milliseconds: 10));
}

void main() {
  testWidgets('loads one page and appends the next near the end', (
    WidgetTester tester,
  ) async {
    final repository = FakeConversationRepository(45);
    final container = await _seededContainer(repository);
    await _pumpScreen(tester, container);

    final first = container.read(conversationsPageProvider).requireValue;
    expect(first.items, hasLength(30));
    expect(find.text('Thread 0'), findsOneWidget);

    final int before = repository.pageCalls;
    await tester.drag(find.byType(ListView), const Offset(0, -3000));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));

    expect(
      repository.pageCalls,
      greaterThan(before),
      reason: 'reaching the end must request the next page',
    );

    await tester.drag(find.byType(ListView), const Offset(0, -3000));
    await tester.pumpAndSettle(const Duration(milliseconds: 50));

    expect(find.text('Thread 44'), findsOneWidget);
    expect(
      container.read(conversationsPageProvider).requireValue.hasMore,
      isFalse,
    );
  });

  testWidgets('search still filters over the full in-memory list', (
    WidgetTester tester,
  ) async {
    final repository = FakeConversationRepository(45);
    final container = await _seededContainer(repository);
    await _pumpScreen(tester, container);

    await tester.enterText(find.byType(TextField), 'Thread 7');
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump();

    expect(find.widgetWithText(ConversationTile, 'Thread 7'), findsOneWidget);
    expect(find.text('Thread 0'), findsNothing);
  });
}

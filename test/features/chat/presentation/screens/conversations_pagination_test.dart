import 'package:chat_ai_app/core/presentation/clipboard/clipboard_service.dart';
import 'package:chat_ai_app/features/chat/data/datasources/prefs_conversation_store.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversation_repository_provider.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversations_page_provider.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/initial_chat_snapshot.dart';
import 'package:chat_ai_app/features/chat/presentation/screens/conversations_screen.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/conversation_parts.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/chat_container.dart';
import '../../../../helpers/fake_conversation_repository.dart';
import '../../../../helpers/l10n.dart';

class _RecordingClipboard implements ClipboardService {
  String? text;

  @override
  Future<bool> setText(String value) async {
    text = value;
    return true;
  }
}

Future<ProviderContainer> _seededContainer(
  FakeConversationRepository repository, {
  List<Override> extraOverrides = const <Override>[],
}) async {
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
      ...extraOverrides,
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

  testWidgets('search filters titles through the repository', (
    WidgetTester tester,
  ) async {
    final repository = FakeConversationRepository(45);
    final container = await _seededContainer(repository);
    await _pumpScreen(tester, container);

    await tester.enterText(find.byType(TextField), 'Thread 7');
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump(const Duration(milliseconds: 10));

    expect(find.widgetWithText(ConversationTile, 'Thread 7'), findsOneWidget);
    expect(find.text('Thread 0'), findsNothing);
  });

  testWidgets('body search finds a thread that is not hydrated', (
    WidgetTester tester,
  ) async {
    final repository = FakeConversationRepository(45);
    repository.stored['spare'] = const Conversation(
      id: 'spare',
      title: 'Spare',
      updatedAtMs: 1,
      messages: <Message>[
        Message(text: 'needle in the body', role: MessageRole.user),
      ],
    );
    final container = await _seededContainer(repository);
    await _pumpScreen(tester, container);

    await tester.enterText(find.byType(TextField), 'needle');
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump(const Duration(milliseconds: 10));

    expect(find.widgetWithText(ConversationTile, 'Spare'), findsOneWidget);
  });

  testWidgets('export loads an unhydrated thread before copying', (
    WidgetTester tester,
  ) async {
    final repository = FakeConversationRepository(45);
    repository.stored['c0'] = const Conversation(
      id: 'c0',
      title: 'Thread 0',
      updatedAtMs: 45,
      messages: <Message>[Message(text: 'stored body', role: MessageRole.user)],
    );
    final clipboard = _RecordingClipboard();
    final container = await _seededContainer(
      repository,
      extraOverrides: <Override>[
        initialChatSnapshotProvider.overrideWithValue((
          conversations: <Conversation>[
            const Conversation(
              id: 'c0',
              title: 'Thread 0',
              updatedAtMs: 45,
              messages: <Message>[],
            ),
          ],
          activeId: 'c0',
        )),
        initialHydratedConversationIdsProvider.overrideWithValue(
          const <String>{},
        ),
        clipboardServiceProvider.overrideWithValue(clipboard),
      ],
    );
    await _pumpScreen(tester, container);

    final Finder tile = find.widgetWithText(ConversationTile, 'Thread 0');
    await tester.tap(
      find.descendant(
        of: tile,
        matching: find.byWidgetPredicate(
          (Widget widget) => widget is PopupMenuButton,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(enL10n.exportConversation));
    await tester.pumpAndSettle();

    expect(clipboard.text, contains('stored body'));
  });
}

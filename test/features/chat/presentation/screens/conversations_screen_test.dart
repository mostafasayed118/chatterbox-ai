import 'package:chat_ai_app/app/listeners/persistence_failure_listener.dart';
import 'package:chat_ai_app/core/presentation/layout/app_layout.dart';
import 'package:chat_ai_app/features/chat/domain/entities/chat_state.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversation_providers.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/chat_provider.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/initial_chat_snapshot.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/persistence_status.dart';
import 'package:chat_ai_app/features/chat/presentation/screens/conversations_screen.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/chat_container.dart';
import '../../../../helpers/counting_conversation_store.dart';
import '../../../../helpers/l10n.dart';

/// Starts the list with no saved threads.
///
/// A real boot always seeds one empty thread, so the truly-empty list is only
/// reachable through an explicit state; the screen still has to render it.
class _NoThreadsNotifier extends ChatNotifier {
  @override
  ChatState build() {
    // Wire the real repository and listeners first; only the start differs.
    super.build();
    return const ChatState();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pumpScreen(
    WidgetTester tester,
    ProviderContainer container,
  ) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: PersistenceFailureListener(child: ConversationsScreen()),
        ),
      ),
    );
    await tester.pump();
  }

  /// Pumps a host screen and pushes the Chats screen on top of it, so a pop is
  /// observable.
  Future<void> pumpPushedScreen(
    WidgetTester tester,
    ProviderContainer container,
  ) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder:
                (BuildContext context) => Scaffold(
                  body: Center(
                    child: TextButton(
                      onPressed:
                          () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const ConversationsScreen(),
                            ),
                          ),
                      child: const Text('open chats'),
                    ),
                  ),
                ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open chats'));
    await tester.pumpAndSettle();
  }

  /// The new-chat text button of the empty state (the app bar exposes an icon,
  /// not a label).
  Finder emptyNewChat() => find.ancestor(
    of: find.text(enL10n.newChat),
    matching: find.byWidgetPredicate((Widget widget) => widget is TextButton),
  );

  testWidgets('the new-chat action still works at 150 saved threads', (
    WidgetTester tester,
  ) async {
    final conversations = <Conversation>[
      for (var i = 0; i < 150; i++)
        Conversation(
          id: 'c$i',
          messages: const <Message>[],
          updatedAtMs: i + 1,
        ),
    ];
    final before = <String>{for (final c in conversations) c.id};
    final ProviderContainer container = await buildChatContainer(
      extraOverrides: <Override>[
        initialChatSnapshotProvider.overrideWithValue((
          conversations: conversations,
          activeId: 'c0',
        )),
      ],
    );
    await pumpScreen(tester, container);

    await tester.tap(find.byTooltip(enL10n.newChat));
    await tester.pump();

    expect(find.text(enL10n.chatLimitReached), findsNothing);
    final state = container.read(chatProvider);
    expect(state.conversations, hasLength(151));
    expect(state.activeId, isNotNull);
    expect(state.activeId, isNot(isIn(before)));
    expect(state.messages, isEmpty);
  });

  testWidgets('a failed write shows the persistence snackbar once', (
    WidgetTester tester,
  ) async {
    final store = ScriptedConversationStore(saveResult: false);
    final ProviderContainer container = await buildChatContainer(
      extraOverrides: <Override>[
        conversationStoreProvider.overrideWithValue(store),
      ],
    );
    await pumpScreen(tester, container);
    expect(find.text(enL10n.persistenceFailed), findsNothing);

    await container.read(chatProvider.notifier).clear().done;
    await tester.pump();
    await tester.pump();

    expect(find.text(enL10n.persistenceFailed), findsOneWidget);
    expect(find.byType(SnackBar), findsOneWidget);
    expect(container.read(persistenceStatusProvider), 1);
  });

  testWidgets('the delete dialog is titled and its confirm is error-red', (
    WidgetTester tester,
  ) async {
    final ProviderContainer container = await buildChatContainer(
      extraOverrides: <Override>[
        initialChatSnapshotProvider.overrideWithValue((
          conversations: <Conversation>[
            const Conversation(
              id: 'c1',
              title: 'First chat',
              messages: <Message>[],
              updatedAtMs: 1,
            ),
          ],
          activeId: 'c1',
        )),
      ],
    );
    await pumpScreen(tester, container);

    await tester.tap(
      find.byWidgetPredicate((Widget widget) => widget is PopupMenuButton),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(enL10n.deleteConversation));
    await tester.pumpAndSettle();

    final AlertDialog dialog = tester.widget<AlertDialog>(
      find.byType(AlertDialog),
    );
    expect(
      (dialog.title! as Text).data,
      enL10n.deleteConversation,
      reason: 'a destructive dialog names the action it confirms',
    );

    final TextButton confirm = tester.widget<TextButton>(
      find.widgetWithText(TextButton, enL10n.deleteConversation),
    );
    final ColorScheme colors =
        Theme.of(tester.element(find.byType(AlertDialog))).colorScheme;
    expect(
      confirm.style!.foregroundColor!.resolve(<WidgetState>{}),
      colors.error,
      reason: 'the destructive confirm is painted with the error role',
    );
  });

  testWidgets('the empty list offers a new chat that pops back to Home', (
    WidgetTester tester,
  ) async {
    final ProviderContainer container = await buildChatContainer(
      extraOverrides: <Override>[
        chatProvider.overrideWith(_NoThreadsNotifier.new),
      ],
    );
    await pumpPushedScreen(tester, container);

    expect(find.text(enL10n.noConversations), findsOneWidget);
    expect(find.byIcon(Icons.chat_bubble_outline), findsOneWidget);
    expect(emptyNewChat(), findsOneWidget);

    await tester.tap(emptyNewChat());
    await tester.pumpAndSettle();

    expect(
      find.byType(ConversationsScreen),
      findsNothing,
      reason: 'the action returns to the screen the list was opened from',
    );
    expect(find.text('open chats'), findsOneWidget);
    expect(container.read(chatProvider).conversations, hasLength(1));
  });

  testWidgets('deleting a chat confirms with a toast', (
    WidgetTester tester,
  ) async {
    final ProviderContainer container = await buildChatContainer(
      extraOverrides: <Override>[
        initialChatSnapshotProvider.overrideWithValue((
          conversations: <Conversation>[
            const Conversation(
              id: 'c1',
              title: 'First chat',
              messages: <Message>[],
              updatedAtMs: 1,
            ),
          ],
          activeId: 'c1',
        )),
      ],
    );
    await pumpScreen(tester, container);

    await tester.tap(
      find.byWidgetPredicate((Widget widget) => widget is PopupMenuButton),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(enL10n.deleteConversation));
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(TextButton, enL10n.deleteConversation),
    );
    await tester.pumpAndSettle();

    expect(find.text(enL10n.conversationDeleted), findsOneWidget);
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets('renaming a chat confirms with a toast', (
    WidgetTester tester,
  ) async {
    final ProviderContainer container = await buildChatContainer(
      extraOverrides: <Override>[
        initialChatSnapshotProvider.overrideWithValue((
          conversations: <Conversation>[
            const Conversation(
              id: 'c1',
              title: 'First chat',
              messages: <Message>[],
              updatedAtMs: 1,
            ),
          ],
          activeId: 'c1',
        )),
      ],
    );
    await pumpScreen(tester, container);

    await tester.tap(
      find.byWidgetPredicate((Widget widget) => widget is PopupMenuButton),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(enL10n.renameConversation));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      'Renamed chat',
    );
    await tester.pump();
    await tester.tap(find.text(enL10n.done));
    await tester.pumpAndSettle();

    expect(find.text(enL10n.conversationRenamed), findsOneWidget);
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets('a search with no matches shows copy and no new-chat action', (
    WidgetTester tester,
  ) async {
    final ProviderContainer container = await buildChatContainer(
      extraOverrides: <Override>[
        initialChatSnapshotProvider.overrideWithValue((
          conversations: <Conversation>[
            const Conversation(
              id: 'c1',
              title: 'First chat',
              messages: <Message>[],
              updatedAtMs: 1,
            ),
          ],
          activeId: 'c1',
        )),
      ],
    );
    await pumpPushedScreen(tester, container);

    await tester.enterText(find.byType(TextField), 'zzz');
    // The filter trails the field by a 200ms debounce.
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump();

    expect(find.text(enL10n.noSearchResults), findsOneWidget);
    expect(find.byIcon(Icons.search_off), findsOneWidget);
    expect(
      emptyNewChat(),
      findsNothing,
      reason:
          'starting a thread would throw away the search the user is '
          'refining',
    );
  });

  testWidgets('caps the list at 760dp and centers it on a tablet', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1024, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final ProviderContainer container = await buildChatContainer();
    await pumpScreen(tester, container);

    final Rect column = tester.getRect(
      find
          .ancestor(of: find.byType(TextField), matching: find.byType(Column))
          .first,
    );
    expect(column.width, AppContentWidth.list);
    expect(column.left, (1024 - AppContentWidth.list) / 2);
  });
}

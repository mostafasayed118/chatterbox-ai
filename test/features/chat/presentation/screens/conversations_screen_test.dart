import 'package:chat_ai_app/app/listeners/persistence_failure_listener.dart';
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
}

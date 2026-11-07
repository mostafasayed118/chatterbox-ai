import 'package:chat_ai_app/core/presentation/layout/app_layout.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/initial_chat_snapshot.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/message_list.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/home_harness.dart';
import '../../../../helpers/l10n.dart';

/// The tablet shell: the conversation list and the chat share one window at
/// the expanded breakpoint, and the phone keeps the push-navigation flow.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const Key conversationsPane = Key('conversations-pane');
  const Key chatPane = Key('chat-pane');

  List<Override> seedThreads() => <Override>[
    initialChatSnapshotProvider.overrideWithValue((
      conversations: <Conversation>[
        const Conversation(
          id: 'c1',
          title: 'First',
          messages: <Message>[
            Message(text: 'First thread message', role: MessageRole.user),
          ],
          updatedAtMs: 2,
        ),
        const Conversation(
          id: 'c2',
          title: 'Second',
          messages: <Message>[
            Message(text: 'Second thread message', role: MessageRole.user),
          ],
          updatedAtMs: 1,
        ),
      ],
      activeId: 'c1',
    )),
  ];

  Future<void> settle(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
  }

  testWidgets('at 840dp the list and the chat share the window', (
    WidgetTester tester,
  ) async {
    await pumpHomeScreen(
      tester,
      size: const Size(840, 900),
      extraOverrides: seedThreads(),
    );
    await settle(tester);

    expect(find.byKey(conversationsPane), findsOneWidget);
    expect(find.byKey(chatPane), findsOneWidget);
    expect(find.text(enL10n.conversationsTitle), findsOneWidget);

    final Rect list = tester.getRect(find.byKey(conversationsPane));
    final Rect chat = tester.getRect(find.byKey(chatPane));
    expect(list.width, AppContentWidth.listPane);
    expect(chat.left, greaterThan(list.right));

    final Rect transcript = tester.getRect(find.byType(MessageList));
    expect(transcript.left, greaterThanOrEqualTo(chat.left));
    expect(transcript.right, lessThanOrEqualTo(chat.right));
  });

  testWidgets('the Chats action is redundant and hidden in split view', (
    WidgetTester tester,
  ) async {
    await pumpHomeScreen(
      tester,
      size: const Size(1024, 900),
      extraOverrides: seedThreads(),
    );
    await settle(tester);

    expect(find.byIcon(Icons.history), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(conversationsPane),
        matching: find.byIcon(Icons.add_comment_outlined),
      ),
      findsOneWidget,
    );
  });

  testWidgets('tapping a row swaps the chat without leaving the shell', (
    WidgetTester tester,
  ) async {
    await pumpHomeScreen(
      tester,
      size: const Size(1024, 900),
      extraOverrides: seedThreads(),
    );
    await settle(tester);

    expect(find.text('First thread message'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byKey(conversationsPane),
        matching: find.text('Second'),
      ),
    );
    await settle(tester);
    await settle(tester);

    expect(find.text('Second thread message'), findsOneWidget);
    expect(find.text('First thread message'), findsNothing);
    expect(
      find.byKey(conversationsPane),
      findsOneWidget,
      reason: 'opening a thread must not pop the tablet shell',
    );
  });

  testWidgets('the pane header starts a thread without popping', (
    WidgetTester tester,
  ) async {
    await pumpHomeScreen(
      tester,
      size: const Size(1024, 900),
      extraOverrides: seedThreads(),
    );
    await settle(tester);

    await tester.tap(
      find.descendant(
        of: find.byKey(conversationsPane),
        matching: find.byIcon(Icons.add_comment_outlined),
      ),
    );
    await settle(tester);

    expect(find.text(enL10n.emptyTitle), findsOneWidget);
    expect(find.byKey(conversationsPane), findsOneWidget);
  });

  testWidgets('a phone keeps the single-pane flow and pushes Chats', (
    WidgetTester tester,
  ) async {
    await pumpHomeScreen(
      tester,
      size: const Size(411, 914),
      extraOverrides: seedThreads(),
    );
    await settle(tester);

    expect(find.byKey(conversationsPane), findsNothing);
    expect(find.byKey(chatPane), findsNothing);

    await tester.tap(find.byIcon(Icons.history));
    await tester.pumpAndSettle();
    expect(find.text('conversations screen'), findsOneWidget);
  });

  testWidgets('Arabic puts the list on the right and the chat on the left', (
    WidgetTester tester,
  ) async {
    await pumpHomeScreen(
      tester,
      size: const Size(1024, 900),
      locale: const Locale('ar'),
      extraOverrides: seedThreads(),
    );
    await settle(tester);

    final Rect list = tester.getRect(find.byKey(conversationsPane));
    final Rect chat = tester.getRect(find.byKey(chatPane));
    expect(list.left, greaterThan(chat.left));
    expect(chat.right, lessThanOrEqualTo(list.left));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the split view survives text scale 2.0', (
    WidgetTester tester,
  ) async {
    await pumpHomeScreen(
      tester,
      size: const Size(1024, 900),
      textScaler: 2,
      extraOverrides: seedThreads(),
    );
    await settle(tester);

    expect(tester.takeException(), isNull);
    expect(find.byKey(conversationsPane), findsOneWidget);
    expect(find.byKey(chatPane), findsOneWidget);
  });
}

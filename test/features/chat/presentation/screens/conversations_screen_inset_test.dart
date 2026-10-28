import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/initial_chat_snapshot.dart';
import 'package:chat_ai_app/features/chat/presentation/screens/conversations_screen.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/chat_container.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const double screenHeight = 600;

  Future<void> pumpScreen(
    WidgetTester tester, {
    required double bottomInset,
  }) async {
    tester.view.physicalSize = const Size(800, screenHeight);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = FakeViewPadding(bottom: bottomInset);
    addTearDown(tester.view.reset);

    final conversations = <Conversation>[
      const Conversation(id: 'c1', messages: <Message>[], updatedAtMs: 1),
      const Conversation(id: 'c2', messages: <Message>[], updatedAtMs: 2),
    ];
    final ProviderContainer container = await buildChatContainer(
      extraOverrides: <Override>[
        initialChatSnapshotProvider.overrideWithValue((
          conversations: conversations,
          activeId: 'c1',
        )),
      ],
    );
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
    await tester.pump();
  }

  testWidgets('the conversations list stops above the system nav inset', (
    WidgetTester tester,
  ) async {
    await pumpScreen(tester, bottomInset: 48);

    expect(find.byType(ListView), findsOneWidget);
    final double listBottom = tester.getRect(find.byType(ListView)).bottom;
    expect(listBottom, lessThanOrEqualTo(screenHeight - 48));
  });

  testWidgets('a zero bottom inset leaves the list flush with the screen', (
    WidgetTester tester,
  ) async {
    await pumpScreen(tester, bottomInset: 0);

    expect(find.byType(ListView), findsOneWidget);
    final double listBottom = tester.getRect(find.byType(ListView)).bottom;
    expect(listBottom, moreOrLessEquals(screenHeight));
  });
}

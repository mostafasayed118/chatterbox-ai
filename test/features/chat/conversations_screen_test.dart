import 'package:chat_ai_app/core/chat/message.dart';
import 'package:chat_ai_app/core/storage/conversation.dart';
import 'package:chat_ai_app/features/chat/providers/chat_provider.dart';
import 'package:chat_ai_app/features/chat/providers/conversation_repository.dart';
import 'package:chat_ai_app/features/chat/providers/initial_chat_snapshot.dart';
import 'package:chat_ai_app/features/chat/screens/conversations_screen.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/chat_container.dart';
import '../../helpers/l10n.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'the new-chat action reports the limit instead of popping the screen',
    (WidgetTester tester) async {
      final conversations = <Conversation>[
        for (var i = 0; i < ConversationRepository.maxConversations; i++)
          Conversation(
            id: 'c$i',
            messages: const <Message>[],
            updatedAtMs: i + 1,
          ),
      ];
      final ProviderContainer container = await buildChatContainer(
        extraOverrides: <Override>[
          initialChatSnapshotProvider.overrideWithValue((
            conversations: conversations,
            activeId: 'c0',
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

      await tester.tap(find.byTooltip(enL10n.newChat));
      await tester.pump();

      expect(find.text(enL10n.chatLimitReached), findsOneWidget);
      expect(find.byType(ConversationsScreen), findsOneWidget);
      expect(
        container.read(chatProvider).conversations,
        hasLength(ConversationRepository.maxConversations),
        reason: 'the refused action must not add a thread',
      );
    },
  );
}

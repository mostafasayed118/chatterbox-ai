import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/core/presentation/theme/app_theme.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/message_bubble.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<Color> bubbleColor(WidgetTester tester, ThemeData theme) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(
          body: MessageBubble(
            message: Message(text: 'answer', role: MessageRole.assistant),
            isLastAssistant: true,
          ),
        ),
      ),
    );
    // Sequential pumps in one test animate between themes; settle to the
    // requested brightness before reading the resolved colour.
    await tester.pumpAndSettle();
    final Container bubble = tester.widget<Container>(
      find
          .descendant(
            of: find.byType(MessageBubble),
            matching: find.byType(Container),
          )
          .first,
    );
    return (bubble.decoration! as BoxDecoration).color!;
  }

  testWidgets('the same assistant bubble resolves each theme palette', (
    tester,
  ) async {
    final Color inLight = await bubbleColor(tester, lightModeTheme);
    final Color inDark = await bubbleColor(tester, darkModeTheme);

    expect(inLight, const ChatPalette.light().assistantBubble);
    expect(inDark, const ChatPalette.dark().assistantBubble);
    expect(inLight, isNot(inDark));
  });
}

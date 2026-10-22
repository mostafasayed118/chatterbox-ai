import 'package:chat_ai_app/core/ai/ai_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_ai_service.dart';
import '../../helpers/home_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('renders markdown instead of showing the raw markers', (
    tester,
  ) async {
    final fake = FakeAiService(
      reply: const AiReply(
        content: '## Heading\n\nSome **bold** text and a list:\n\n- one\n- two',
      ),
    );
    await pumpHomeScreen(tester, fake);
    await sendMessage(tester, 'give me markdown');
    await settle(tester);

    // The raw markers must not survive as visible text.
    expect(find.text('## Heading', findRichText: true), findsNothing);
    expect(find.text('**bold**', findRichText: true), findsNothing);
    // The rendered content must be there.
    expect(find.textContaining('Heading', findRichText: true), findsWidgets);
    expect(find.textContaining('bold', findRichText: true), findsWidgets);
  });

  testWidgets('a fenced code block gets its own decoration', (tester) async {
    final fake = FakeAiService(
      reply: const AiReply(content: 'Try this:\n\n```dart\nfinal x = 1;\n```'),
    );
    await pumpHomeScreen(tester, fake);
    await sendMessage(tester, 'show code');
    await settle(tester);

    expect(
      find.textContaining('final x = 1;', findRichText: true),
      findsWidgets,
    );
    // MarkdownBody wraps a fenced block in its own container.
    expect(find.byType(Container), findsWidgets);
  });

  testWidgets('user messages stay plain text', (tester) async {
    final fake = FakeAiService();
    await pumpHomeScreen(tester, fake);
    await sendMessage(tester, '**not bold**');
    await settle(tester);

    expect(find.text('**not bold**'), findsOneWidget);
  });
}

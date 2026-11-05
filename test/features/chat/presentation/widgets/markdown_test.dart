import 'package:chat_ai_app/core/ai/domain/ai_service.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/core/presentation/theme/app_theme.dart';
import 'package:chat_ai_app/features/chat/presentation/screens/home_screen.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/message_bubble.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/chat_container.dart';
import '../../../../helpers/fake_ai_gateway.dart';
import '../../../../helpers/fake_ai_service.dart';
import '../../../../helpers/home_harness.dart';
import '../../../../helpers/l10n.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('renders markdown instead of showing the raw markers', (
    tester,
  ) async {
    final gateway = FakeAiGateway(
      reply: const AiReply(
        content: '## Heading\n\nSome **bold** text and a list:\n\n- one\n- two',
      ),
    );
    await pumpHomeScreen(
      tester,
      FakeAiService(models: FakeAiService.widgetModels),
      gateway: gateway,
    );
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
    final gateway = FakeAiGateway(
      reply: const AiReply(content: 'Try this:\n\n```dart\nfinal x = 1;\n```'),
    );
    await pumpHomeScreen(
      tester,
      FakeAiService(models: FakeAiService.widgetModels),
      gateway: gateway,
    );
    await sendMessage(tester, 'show code');
    await settle(tester);

    final Finder codeText = find.byWidgetPredicate(
      (Widget widget) =>
          widget is SelectableText && widget.data == 'final x = 1;',
    );
    expect(codeText, findsOneWidget);

    final SelectableText text = tester.widget<SelectableText>(codeText);
    expect(text.style?.fontFamily, 'monospace');
    expect(text.textAlign, TextAlign.left);

    // The snippet stays LTR even though the surrounding UI may be RTL.
    final Directionality direction = tester.widget<Directionality>(
      find.ancestor(of: codeText, matching: find.byType(Directionality)).first,
    );
    expect(direction.textDirection, TextDirection.ltr);

    // The block is drawn in its own rounded, tinted container.
    final Container block = tester.widget<Container>(
      find.ancestor(of: codeText, matching: find.byType(Container)).first,
    );
    final BoxDecoration decoration = block.decoration! as BoxDecoration;
    expect(decoration.borderRadius, BorderRadius.circular(8));
    expect(decoration.color, isNotNull);
    expect(decoration.color!.a, closeTo(0.10, 0.01));
  });

  testWidgets('a fenced code block stays LTR inside an Arabic layout', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final gateway = FakeAiGateway(
      reply: const AiReply(content: 'جرب ده:\n\n```dart\nfinal x = 1;\n```'),
    );
    final container = await buildChatContainer(gateway: gateway);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: const Locale('ar'),
          theme: lightModeTheme,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const HomeScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'مرحبا');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.send));
    await tester.pump();
    await tester.pump();
    await tester.pump();

    final code = find.textContaining('final x = 1;');
    expect(code, findsWidgets, reason: 'the code block is rendered');

    // The page is RTL; the code block must not be.
    expect(
      Directionality.of(tester.element(find.byType(HomeScreen))),
      TextDirection.rtl,
    );
    expect(Directionality.of(tester.element(code.first)), TextDirection.ltr);
  });

  testWidgets('user messages stay plain text', (tester) async {
    final FakeAiGateway gateway = FakeAiGateway();
    await pumpHomeScreen(
      tester,
      FakeAiService(models: FakeAiService.widgetModels),
      gateway: gateway,
    );
    await sendMessage(tester, '**not bold**');
    await settle(tester);

    expect(find.text('**not bold**'), findsOneWidget);
  });

  testWidgets('an image renders its alt text and never fetches the URL', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: lightModeTheme,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(
          body: MessageBubble(
            message: Message(
              text: '![A red fox](https://example.com/fox.png)',
              role: MessageRole.assistant,
            ),
            isLastAssistant: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('A red fox'), findsOneWidget);
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('an image without alt shows the localized placeholder', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: lightModeTheme,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(
          body: MessageBubble(
            message: Message(
              text: '![](https://example.com/fox.png)',
              role: MessageRole.assistant,
            ),
            isLastAssistant: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(enL10n.imageNotShown), findsOneWidget);
    expect(find.byType(Image), findsNothing);
  });

  test('the markdown sheet is cached per brightness and foreground', () {
    final black = markdownStyleFor(lightModeTheme, Colors.black);
    final white = markdownStyleFor(lightModeTheme, Colors.white);

    expect(black.p!.color, Colors.black);
    expect(white.p!.color, Colors.white);
    expect(
      identical(markdownStyleFor(lightModeTheme, Colors.black), black),
      isTrue,
      reason: 'the same key must reuse the cached sheet',
    );
  });
}

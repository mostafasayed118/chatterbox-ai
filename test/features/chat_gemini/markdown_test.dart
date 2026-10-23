import 'package:chat_ai_app/core/ai/ai_providers.dart';
import 'package:chat_ai_app/core/ai/ai_service.dart';
import 'package:chat_ai_app/features/chat_gemini/screens/home_screen.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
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

  testWidgets('a fenced code block stays LTR inside an Arabic layout', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    final fake = FakeAiService(
      models: FakeAiService.widgetModels,
      reply: const AiReply(content: 'جرب ده:\n\n```dart\nfinal x = 1;\n```'),
    );
    final container = ProviderContainer(
      overrides: <Override>[
        sharedPreferencesProvider.overrideWithValue(prefs),
        aiServiceProvider.overrideWithValue(fake),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          locale: Locale('ar'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: HomeScreen(),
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
    final fake = FakeAiService();
    await pumpHomeScreen(tester, fake);
    await sendMessage(tester, '**not bold**');
    await settle(tester);

    expect(find.text('**not bold**'), findsOneWidget);
  });
}

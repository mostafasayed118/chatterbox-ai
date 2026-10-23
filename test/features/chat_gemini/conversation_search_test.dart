import 'package:chat_ai_app/core/ai/ai_providers.dart';
import 'package:chat_ai_app/core/ai/ai_service.dart';
import 'package:chat_ai_app/features/chat_gemini/providers/chat_provider.dart';
import 'package:chat_ai_app/features/chat_gemini/screens/conversations_screen.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_ai_service.dart';
import '../../helpers/l10n.dart';

/// Seeds two threads:
///   * "alpha chat" -> answer "first answer"
///   * "beta chat"  -> answer "second answer"
Future<ProviderContainer> _seededContainer() async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  final FakeAiService fake = FakeAiService(
    reply: const AiReply(content: 'first answer'),
  );
  final ProviderContainer container = ProviderContainer(
    overrides: <Override>[
      sharedPreferencesProvider.overrideWithValue(prefs),
      aiServiceProvider.overrideWithValue(fake),
    ],
  );
  addTearDown(container.dispose);

  final ChatNotifier notifier = container.read(chatProvider.notifier);
  await notifier.send('alpha chat');
  notifier.newConversation();
  fake.reply = const AiReply(content: 'second answer');
  await notifier.send('beta chat');
  return container;
}

Future<void> _pumpScreen(
  WidgetTester tester,
  ProviderContainer container, {
  Size size = const Size(400, 800),
}) async {
  tester.view.physicalSize = size;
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
  await tester.pump();
}

Future<void> _search(WidgetTester tester, String query) async {
  await tester.enterText(find.byType(TextField), query);
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ConversationsScreen search', () {
    testWidgets('filters by title', (WidgetTester tester) async {
      final ProviderContainer container = await _seededContainer();
      await _pumpScreen(tester, container);

      await _search(tester, 'alpha');

      expect(find.text('alpha chat'), findsOneWidget);
      expect(find.text('beta chat'), findsNothing);
    });

    testWidgets('filters by message body', (WidgetTester tester) async {
      final ProviderContainer container = await _seededContainer();
      await _pumpScreen(tester, container);

      // Not in any title, only in the assistant answer of "beta chat".
      await _search(tester, 'second answer');

      expect(find.text('beta chat'), findsOneWidget);
      expect(find.text('alpha chat'), findsNothing);
    });

    testWidgets('an empty query shows every thread', (
      WidgetTester tester,
    ) async {
      final ProviderContainer container = await _seededContainer();
      await _pumpScreen(tester, container);

      await _search(tester, 'alpha');
      expect(find.text('beta chat'), findsNothing);

      await _search(tester, '');
      expect(find.text('alpha chat'), findsOneWidget);
      expect(find.text('beta chat'), findsOneWidget);
    });

    testWidgets('no match shows the empty label', (WidgetTester tester) async {
      final ProviderContainer container = await _seededContainer();
      await _pumpScreen(tester, container);

      await _search(tester, 'no-such-thread');

      expect(find.text(enL10n.noSearchResults), findsOneWidget);
      expect(find.byType(ListTile), findsNothing);
    });

    testWidgets('the clear button empties the query', (
      WidgetTester tester,
    ) async {
      final ProviderContainer container = await _seededContainer();
      await _pumpScreen(tester, container);

      expect(find.byIcon(Icons.close), findsNothing);
      await _search(tester, 'alpha');
      expect(find.byIcon(Icons.close), findsOneWidget);

      await tester.tap(find.byIcon(Icons.close));
      await tester.pump();

      expect(find.text('alpha chat'), findsOneWidget);
      expect(find.text('beta chat'), findsOneWidget);
      expect(find.byIcon(Icons.close), findsNothing);
    });

    testWidgets('does not overflow at 360 logical pixels', (
      WidgetTester tester,
    ) async {
      final ProviderContainer container = await _seededContainer();
      await _pumpScreen(tester, container, size: const Size(360, 640));

      await _search(tester, 'beta');

      expect(tester.takeException(), isNull);
      expect(find.text('beta chat'), findsOneWidget);
      expect(find.byType(ListView), findsOneWidget);
    });
  });
}

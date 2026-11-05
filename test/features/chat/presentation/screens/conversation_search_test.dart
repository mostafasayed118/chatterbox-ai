import 'package:chat_ai_app/core/ai/domain/ai_service.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/chat_provider.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversation_search.dart';
import 'package:chat_ai_app/features/chat/presentation/screens/conversations_screen.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/conversation_parts.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';

import '../../../../helpers/chat_container.dart';
import '../../../../helpers/fake_ai_gateway.dart';
import '../../../../helpers/l10n.dart';

/// Seeds two threads:
///   * "alpha chat" -> answer "first answer"
///   * "beta chat"  -> answer "second answer"
Future<ProviderContainer> _seededContainer() async {
  final FakeAiGateway gateway = FakeAiGateway(
    reply: const AiReply(content: 'first answer'),
  );
  final ProviderContainer container = await buildChatContainer(
    gateway: gateway,
  );

  final ChatNotifier notifier = container.read(chatProvider.notifier);
  await notifier.send('alpha chat');
  notifier.newConversation();
  gateway.reply = const AiReply(content: 'second answer');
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

/// Types [query] and waits past the search debounce so the filter applies.
Future<void> _search(WidgetTester tester, String query) async {
  await tester.enterText(find.byType(TextField), query);
  await tester.pump(const Duration(milliseconds: 250));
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

    testWidgets('debounces the filter while the user is typing', (
      WidgetTester tester,
    ) async {
      final ProviderContainer container = await _seededContainer();
      await _pumpScreen(tester, container);

      await tester.enterText(find.byType(TextField), 'alpha');
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        find.text('beta chat'),
        findsOneWidget,
        reason: 'the filter must not run on every keystroke',
      );

      await tester.pump(const Duration(milliseconds: 150));
      expect(find.text('beta chat'), findsNothing);
      expect(find.text('alpha chat'), findsOneWidget);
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

  group('ConversationSearchIndex', () {
    Conversation thread({
      required String id,
      required int updatedAtMs,
      String? title,
      String body = '',
    }) {
      return Conversation(
        id: id,
        title: title,
        updatedAtMs: updatedAtMs,
        messages:
            body.isEmpty
                ? const <Message>[]
                : <Message>[Message(text: body, role: MessageRole.assistant)],
      );
    }

    test('matches title and body case-insensitively', () {
      final index = ConversationSearchIndex();
      final alpha = thread(
        id: 'a',
        updatedAtMs: 1,
        title: 'Alpha Chat',
        body: 'First Answer',
      );
      final beta = thread(id: 'b', updatedAtMs: 2, body: 'Second Answer');

      expect(index.filter(<Conversation>[alpha, beta], 'ALPHA'), <Conversation>[
        alpha,
      ]);
      expect(
        index.filter(<Conversation>[alpha, beta], 'second answer'),
        <Conversation>[beta],
      );
      expect(index.filter(<Conversation>[alpha, beta], '  '), <Conversation>[
        alpha,
        beta,
      ]);
    });

    test('reuses a haystack until the thread timestamp changes', () {
      final index = ConversationSearchIndex();
      final original = thread(
        id: 'a',
        updatedAtMs: 1,
        title: 'Alpha',
        body: 'needle',
      );

      expect(index.filter(<Conversation>[original], 'needle'), hasLength(1));
      expect(index.cachedThreads, 1);

      final edited = thread(
        id: 'a',
        updatedAtMs: 2,
        title: 'Alpha',
        body: 'different',
      );
      expect(index.filter(<Conversation>[edited], 'needle'), isEmpty);
      expect(
        index.cachedThreads,
        1,
        reason: 'a newer timestamp must rebuild the haystack',
      );
      expect(index.filter(<Conversation>[], 'needle'), isEmpty);
      expect(index.cachedThreads, 0, reason: 'removed threads leave the cache');
    });

    test('memoizes the result until the list or query changes', () {
      final index = ConversationSearchIndex();
      final alpha = thread(id: 'a', updatedAtMs: 1, title: 'Alpha');
      final beta = thread(id: 'b', updatedAtMs: 2, title: 'Beta');
      final threads = <Conversation>[alpha, beta];

      final first = index.filter(threads, 'alpha');
      expect(identical(index.filter(threads, 'alpha'), first), isTrue);
      expect(index.filter(threads, 'beta'), <Conversation>[beta]);
    });
  });

  group('formatConversationDate', () {
    final DateTime stamp = DateTime(2026, 10, 24, 15, 7);

    test('honours the 12-hour device setting', () {
      final String label = formatConversationDate(
        'en',
        stamp.millisecondsSinceEpoch,
        alwaysUse24HourFormat: false,
      );

      expect(label, DateFormat.MMMd('en').add_jm().format(stamp));
      expect(label, contains('3:07'));
    });

    test('honours the 24-hour device setting', () {
      final String label = formatConversationDate(
        'en',
        stamp.millisecondsSinceEpoch,
        alwaysUse24HourFormat: true,
      );

      expect(label, DateFormat.MMMd('en').add_Hm().format(stamp));
      expect(label, contains('15:07'));
    });

    test('a corrupt timestamp renders no date instead of 1970', () {
      expect(
        formatConversationDate('en', 0, alwaysUse24HourFormat: true),
        isEmpty,
      );
      expect(
        formatConversationDate('en', -1, alwaysUse24HourFormat: false),
        isEmpty,
      );
    });
  });
}

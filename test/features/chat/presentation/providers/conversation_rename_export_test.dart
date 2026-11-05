import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/core/presentation/clipboard/clipboard_service.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/features/chat/domain/ports/conversation_store.dart';
import 'package:chat_ai_app/features/chat/data/datasources/prefs_conversation_store.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/chat_provider.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversation_export.dart';
import 'package:chat_ai_app/features/chat/presentation/screens/conversations_screen.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../helpers/chat_container.dart';
import '../../../../helpers/fake_ai_gateway.dart';
import '../../../../helpers/l10n.dart';

class _FakeClipboardService implements ClipboardService {
  _FakeClipboardService({this.result = true});

  final List<String> copied = <String>[];
  final bool result;

  @override
  Future<bool> setText(String text) async {
    copied.add(text);
    return result;
  }
}

class _ThrowingClipboardService implements ClipboardService {
  @override
  Future<bool> setText(String text) async =>
      throw PlatformException(code: 'clipboard-unavailable');
}

Message _user(String text) => Message(text: text, role: MessageRole.user);
Message _assistant(String text) =>
    Message(text: text, role: MessageRole.assistant);

Future<void> _openTileMenu(WidgetTester tester) async {
  final menuButton = find.descendant(
    of: find.byType(ListTile),
    matching: find.byType(IconButton),
  );
  expect(menuButton, findsOneWidget);
  await tester.tap(menuButton);
  await tester.pumpAndSettle();
}

Future<void> _openRenameDialog(WidgetTester tester) async {
  await tester.tap(find.text(enL10n.renameConversation));
  // The focused title field blinks, so pumpAndSettle would never settle.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

Finder _dialogField() => find.descendant(
  of: find.byType(AlertDialog),
  matching: find.byType(TextField),
);

Future<ProviderContainer> _pumpScreen(
  WidgetTester tester, {
  required SharedPreferences prefs,
  required List<Conversation> conversations,
  List<Override> extraOverrides = const <Override>[],
}) async {
  final store = PrefsConversationStore(prefs);
  await store.saveAll(conversations);
  await store.saveActiveId(conversations.first.id);

  final container = await buildChatContainer(
    gateway: FakeAiGateway(),
    prefs: prefs,
    extraOverrides: extraOverrides,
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
  return container;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('conversationToMarkdown', () {
    test(
      'renders title, roles and order with one blank line between turns',
      () {
        final conversation = Conversation(
          id: 'c1',
          title: 'Trip plan',
          updatedAtMs: 1,
          messages: <Message>[
            _user('Plan a trip'),
            _assistant('Sure!'),
            _user('Go on'),
          ],
        );

        expect(
          conversationToMarkdown(conversation, fallbackTitle: 'New chat'),
          '# Trip plan\n\n'
          '## You\n'
          'Plan a trip\n\n'
          '## Assistant\n'
          'Sure!\n\n'
          '## You\n'
          'Go on',
        );
      },
    );

    test('uses the fallback title for an untitled thread', () {
      const conversation = Conversation(
        id: 'c1',
        messages: <Message>[],
        updatedAtMs: 1,
      );

      expect(
        conversationToMarkdown(conversation, fallbackTitle: 'New chat'),
        '# New chat',
      );
    });
  });

  group('rename persistence', () {
    test('trims, applies immediately and survives reload', () async {
      final prefs = await mockPreferences();
      final container = await buildChatContainer(
        gateway: FakeAiGateway(),
        prefs: prefs,
      );
      final notifier = container.read(chatProvider.notifier);
      await notifier.send('first message');
      final id = container.read(chatProvider).activeId!;

      final write = notifier.renameConversation(id, '  Renamed  ');

      expect(container.read(chatProvider).active!.title, 'Renamed');
      expect(await write.done, isTrue);
      expect(PrefsConversationStore(prefs).loadAll().single.title, 'Renamed');

      final reloaded = await buildChatContainer(
        gateway: FakeAiGateway(),
        prefs: prefs,
      );
      expect(reloaded.read(chatProvider).active!.title, 'Renamed');
      expect(reloaded.read(chatProvider).activeId, id);
    });

    test(
      'rejects empty and whitespace titles without touching the disk',
      () async {
        final prefs = await mockPreferences();
        final container = await buildChatContainer(
          gateway: FakeAiGateway(),
          prefs: prefs,
        );
        final notifier = container.read(chatProvider.notifier);
        await notifier.send('first message');
        final id = container.read(chatProvider).activeId!;
        final String before = container.read(chatProvider).active!.title!;

        expect(await notifier.renameConversation(id, '').done, isFalse);
        expect(await notifier.renameConversation(id, '   ').done, isFalse);

        expect(container.read(chatProvider).active!.title, before);
        expect(PrefsConversationStore(prefs).loadAll().single.title, before);
      },
    );

    test('a no-op rename keeps timestamp, order and stored bytes', () async {
      final prefs = await mockPreferences();
      final store = PrefsConversationStore(prefs);
      const older = Conversation(
        id: 'older',
        title: 'Alpha',
        updatedAtMs: 1,
        messages: <Message>[],
      );
      const newer = Conversation(
        id: 'newer',
        title: 'Beta',
        updatedAtMs: 2,
        messages: <Message>[],
      );
      await store.saveAll(<Conversation>[older, newer]);
      final container = await buildChatContainer(
        gateway: FakeAiGateway(),
        prefs: prefs,
      );
      final notifier = container.read(chatProvider.notifier);

      expect(
        container.read(chatProvider).conversations.map((c) => c.id),
        <String>['newer', 'older'],
      );
      final rawBefore = prefs.getString(
        ConversationStore.conversationKey(older.id),
      );

      final bool renamed =
          await notifier.renameConversation(older.id, '  Alpha  ').done;

      expect(renamed, isTrue);
      final after = container.read(chatProvider);
      expect(after.conversations.map((c) => c.id), <String>[
        'newer',
        'older',
      ], reason: 'a no-op rename must not move the thread');
      expect(
        after.conversations.last.updatedAtMs,
        1,
        reason: 'a no-op rename must not restamp the thread',
      );
      expect(after.conversations.last.title, 'Alpha');
      expect(
        prefs.getString(ConversationStore.conversationKey(older.id)),
        rawBefore,
        reason: 'a no-op rename must not rewrite the stored record',
      );
      expect(PrefsConversationStore(prefs).loadAll().map((c) => c.id), <String>[
        'newer',
        'older',
      ]);
    });
  });

  group('conversation menu', () {
    testWidgets('rename prefills, submits the trimmed value and persists', (
      tester,
    ) async {
      final prefs = await mockPreferences();
      final seeded = Conversation(
        id: 'c1',
        title: 'Old title',
        updatedAtMs: 1,
        messages: <Message>[_user('hello'), _assistant('hi')],
      );
      final container = await _pumpScreen(
        tester,
        prefs: prefs,
        conversations: <Conversation>[seeded],
      );

      await _openTileMenu(tester);
      await _openRenameDialog(tester);

      final field = _dialogField();
      expect(tester.widget<TextField>(field).controller!.text, 'Old title');

      await tester.enterText(field, '  Renamed title  ');
      await tester.pump();
      await tester.tap(find.text(enL10n.done));
      await tester.pump();
      // The write is fire-and-forget; a second frame flushes its microtasks.
      await tester.pump();

      expect(container.read(chatProvider).active!.title, 'Renamed title');
      expect(
        PrefsConversationStore(prefs).loadAll().single.title,
        'Renamed title',
      );
      expect(find.text('Renamed title'), findsOneWidget);
    });

    testWidgets('cancel leaves the title unchanged and unpersisted', (
      tester,
    ) async {
      final prefs = await mockPreferences();
      final seeded = Conversation(
        id: 'c1',
        title: 'Old title',
        updatedAtMs: 1,
        messages: <Message>[_user('hello')],
      );
      final container = await _pumpScreen(
        tester,
        prefs: prefs,
        conversations: <Conversation>[seeded],
      );

      await _openTileMenu(tester);
      await _openRenameDialog(tester);

      await tester.enterText(_dialogField(), 'Discarded');
      await tester.pump();
      await tester.tap(find.text(enL10n.cancel));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(container.read(chatProvider).active!.title, 'Old title');
      expect(PrefsConversationStore(prefs).loadAll().single.title, 'Old title');
      expect(find.text('Discarded'), findsNothing);
    });

    testWidgets(
      'an untitled thread starts empty and cannot save the fallback title',
      (tester) async {
        final prefs = await mockPreferences();
        final seeded = Conversation(
          id: 'c1',
          updatedAtMs: 1,
          messages: <Message>[_user('hello')],
        );
        final container = await _pumpScreen(
          tester,
          prefs: prefs,
          conversations: <Conversation>[seeded],
        );
        final String rawBefore =
            prefs.getString(ConversationStore.conversationKey(seeded.id))!;

        await _openTileMenu(tester);
        await _openRenameDialog(tester);

        final field = _dialogField();
        expect(
          tester.widget<TextField>(field).controller!.text,
          isEmpty,
          reason: 'the localized fallback is not the real title',
        );
        final TextButton done = tester.widget<TextButton>(
          find.widgetWithText(TextButton, enL10n.done),
        );
        expect(done.onPressed, isNull, reason: 'Done is disabled while empty');

        await tester.tap(find.widgetWithText(TextButton, enL10n.done));
        await tester.pump();
        await tester.pump();
        await tester.tap(find.widgetWithText(TextButton, enL10n.cancel));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(container.read(chatProvider).active!.title, isNull);
        expect(PrefsConversationStore(prefs).loadAll().single.title, isNull);
        expect(
          prefs.getString(ConversationStore.conversationKey(seeded.id)),
          rawBefore,
          reason: 'pressing Done on an untitled thread must write nothing',
        );
      },
    );

    testWidgets('export copies the transcript Markdown and confirms it', (
      tester,
    ) async {
      final prefs = await mockPreferences();
      final clipboard = _FakeClipboardService();
      final seeded = Conversation(
        id: 'c1',
        title: 'Trip plan',
        updatedAtMs: 1,
        messages: <Message>[_user('Plan a trip'), _assistant('Sure!')],
      );
      await _pumpScreen(
        tester,
        prefs: prefs,
        conversations: <Conversation>[seeded],
        extraOverrides: <Override>[
          clipboardServiceProvider.overrideWithValue(clipboard),
        ],
      );

      await _openTileMenu(tester);
      await tester.tap(find.text(enL10n.exportConversation));
      await tester.pump();
      await tester.pump();

      expect(clipboard.copied, <String>[
        '# Trip plan\n\n## You\nPlan a trip\n\n## Assistant\nSure!',
      ]);
      expect(find.text(enL10n.copiedToClipboard), findsOneWidget);

      await tester.pump(const Duration(seconds: 5));
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('a refused export reports the failure', (tester) async {
      final prefs = await mockPreferences();
      final clipboard = _FakeClipboardService(result: false);
      final seeded = Conversation(
        id: 'c1',
        title: 'Trip plan',
        updatedAtMs: 1,
        messages: <Message>[_user('Plan a trip')],
      );
      await _pumpScreen(
        tester,
        prefs: prefs,
        conversations: <Conversation>[seeded],
        extraOverrides: <Override>[
          clipboardServiceProvider.overrideWithValue(clipboard),
        ],
      );

      await _openTileMenu(tester);
      await tester.tap(find.text(enL10n.exportConversation));
      await tester.pump();
      await tester.pump();

      expect(find.text(enL10n.copyFailed), findsOneWidget);
      expect(find.text(enL10n.copiedToClipboard), findsNothing);

      await tester.pump(const Duration(seconds: 5));
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('a throwing export is contained and reported', (tester) async {
      final prefs = await mockPreferences();
      final seeded = Conversation(
        id: 'c1',
        title: 'Trip plan',
        updatedAtMs: 1,
        messages: <Message>[_user('Plan a trip')],
      );
      await _pumpScreen(
        tester,
        prefs: prefs,
        conversations: <Conversation>[seeded],
        extraOverrides: <Override>[
          clipboardServiceProvider.overrideWithValue(
            _ThrowingClipboardService(),
          ),
        ],
      );

      await _openTileMenu(tester);
      await tester.tap(find.text(enL10n.exportConversation));
      await tester.pump();
      await tester.pump();

      // Reaching these assertions proves no async error escaped the handler.
      expect(tester.takeException(), isNull);
      expect(find.text(enL10n.copyFailed), findsOneWidget);
      expect(find.text(enL10n.copiedToClipboard), findsNothing);

      await tester.pump(const Duration(seconds: 5));
      await tester.pump(const Duration(seconds: 1));
    });
  });
}

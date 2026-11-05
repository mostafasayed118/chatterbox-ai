import 'package:chat_ai_app/core/ai/domain/advanced_settings.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/advanced_settings_provider.dart';
import 'package:chat_ai_app/core/storage/presentation/providers/settings_repository_provider.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/core/presentation/theme/app_theme.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/initial_chat_snapshot.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/message_actions.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/message_list.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/chat_container.dart';
import '../../../../helpers/fake_settings_repository.dart';
import '../../../../helpers/l10n.dart';

Finder _dialogField() => find.descendant(
  of: find.byType(AlertDialog),
  matching: find.byType(TextField),
);

Future<void> _pumpEditButton(
  WidgetTester tester, {
  required String text,
  required ValueChanged<String> onSubmit,
  int maxInputChars = 20000,
}) async {
  final settings = FakeSettingsRepository(<String, Object?>{
    AdvancedSettingsNotifier.storageKey:
        AdvancedSettings(maxInputChars: maxInputChars).toJson(),
  });
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        settingsRepositoryProvider.overrideWithValue(settings),
      ],
      child: MaterialApp(
        theme: lightModeTheme,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: MessageEditHarness(text: text, onSubmit: onSubmit),
        ),
      ),
    ),
  );
  // One frame for the settings notifier to resolve, one for the rebuild.
  await tester.pump();
  await tester.pump();
}

/// The edit control alone, so the dialog can be exercised without a thread.
class MessageEditHarness extends StatelessWidget {
  const MessageEditHarness({
    super.key,
    required this.text,
    required this.onSubmit,
  });

  final String text;
  final ValueChanged<String> onSubmit;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topLeft,
      child: EditMessageButton(
        text: text,
        foreground: Colors.black,
        onSubmit: onSubmit,
      ),
    );
  }
}

Future<void> _openEditDialog(WidgetTester tester) async {
  await tester.tap(find.byIcon(Icons.edit_rounded));
  // The focused field blinks, so pumpAndSettle would never settle.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('EditMessageButton dialog', () {
    testWidgets('prefills the current text and submits the trimmed value', (
      WidgetTester tester,
    ) async {
      final List<String> submitted = <String>[];
      await _pumpEditButton(tester, text: 'hello', onSubmit: submitted.add);

      await _openEditDialog(tester);

      final Finder field = _dialogField();
      expect(tester.widget<TextField>(field).controller!.text, 'hello');

      await tester.enterText(field, '  edited text  ');
      await tester.pump();
      await tester.tap(find.widgetWithText(TextButton, enL10n.done));
      await tester.pumpAndSettle();

      expect(submitted, <String>['edited text']);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text(enL10n.messageUpdated), findsOneWidget);
    });

    testWidgets('cancel closes the dialog without submitting', (
      WidgetTester tester,
    ) async {
      final List<String> submitted = <String>[];
      await _pumpEditButton(tester, text: 'hello', onSubmit: submitted.add);

      await _openEditDialog(tester);
      await tester.enterText(_dialogField(), 'discarded');
      await tester.pump();
      await tester.tap(find.widgetWithText(TextButton, enL10n.cancel));
      await tester.pumpAndSettle();

      expect(submitted, isEmpty);
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('whitespace only text cannot be submitted', (
      WidgetTester tester,
    ) async {
      final List<String> submitted = <String>[];
      await _pumpEditButton(tester, text: 'hello', onSubmit: submitted.add);

      await _openEditDialog(tester);
      await tester.enterText(_dialogField(), '   ');
      await tester.pump();

      final TextButton done = tester.widget<TextButton>(
        find.widgetWithText(TextButton, enL10n.done),
      );
      expect(done.onPressed, isNull);

      await tester.tap(find.widgetWithText(TextButton, enL10n.cancel));
      await tester.pumpAndSettle();
      expect(submitted, isEmpty);
    });

    testWidgets('the field enforces the configured input cap', (
      WidgetTester tester,
    ) async {
      final List<String> submitted = <String>[];
      await _pumpEditButton(
        tester,
        text: 'hello',
        onSubmit: submitted.add,
        maxInputChars: 20000,
      );

      await _openEditDialog(tester);

      final Finder field = _dialogField();
      final TextField widget = tester.widget<TextField>(field);
      expect(widget.maxLength, 20000);
      expect(widget.maxLengthEnforcement, MaxLengthEnforcement.enforced);

      await tester.enterText(field, 'a' * 20100);
      await tester.pump();
      expect(
        tester.widget<TextField>(field).controller!.text.length,
        20000,
        reason: 'the oversize tail must be rejected, not submitted',
      );

      await tester.tap(find.widgetWithText(TextButton, enL10n.done));
      await tester.pumpAndSettle();

      expect(submitted.single.length, 20000);
    });
  });

  group('the transcript offers the actions on the right turns', () {
    testWidgets('Edit stays on the last user turn after a normal answer', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1000, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const Conversation seeded = Conversation(
        id: 'thread',
        updatedAtMs: 1,
        messages: <Message>[
          Message(text: 'first question', role: MessageRole.user),
          Message(text: 'first answer', role: MessageRole.assistant),
          Message(text: 'second question', role: MessageRole.user),
          Message(text: 'second answer', role: MessageRole.assistant),
        ],
      );
      final ProviderContainer container = await buildChatContainer(
        extraOverrides: <Override>[
          initialChatSnapshotProvider.overrideWithValue((
            conversations: <Conversation>[seeded],
            activeId: 'thread',
          )),
        ],
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: lightModeTheme,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: MessageList(onPromptSelected: (String _) {})),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(EditMessageButton), findsOneWidget);
      expect(
        tester.widget<EditMessageButton>(find.byType(EditMessageButton)).text,
        'second question',
        reason: 'Edit belongs to the last user turn, not the newest bubble',
      );
      expect(find.byType(RegenerateButton), findsOneWidget);
    });
  });
}

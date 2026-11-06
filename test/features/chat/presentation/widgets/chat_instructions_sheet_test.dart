import 'package:chat_ai_app/features/chat/presentation/providers/chat_provider.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/chat_instructions_sheet.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/chat_container.dart';
import '../../../../helpers/l10n.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<(ProviderContainer, ValueNotifier<ChatInstructionsResult?>)> pumpSheet(
    WidgetTester tester, {
    String? existing,
  }) async {
    final container = await buildChatContainer();
    if (existing != null) {
      await container
          .read(chatProvider.notifier)
          .setConversationInstructions(existing)
          .done;
    }
    final result = ValueNotifier<ChatInstructionsResult?>(null);
    addTearDown(result.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder:
                  (BuildContext context) => TextButton(
                    onPressed: () async {
                      result.value = await showChatInstructionsSheet(context);
                    },
                    child: const Text('open'),
                  ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    return (container, result);
  }

  testWidgets('saves edited instructions for the active thread', (
    WidgetTester tester,
  ) async {
    final (container, result) = await pumpSheet(tester, existing: 'Be brief.');

    expect(find.text('Be brief.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Answer in Arabic.');
    await tester.tap(find.text(enL10n.settingsSave));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(
      container.read(chatProvider).active!.systemPrompt,
      'Answer in Arabic.',
    );
    expect(result.value, ChatInstructionsResult.saved);
    expect(find.text(enL10n.chatInstructions), findsNothing);
  });

  testWidgets('clearing removes the stored instructions', (
    WidgetTester tester,
  ) async {
    final (container, result) = await pumpSheet(tester, existing: 'Be brief.');

    await tester.tap(find.text(enL10n.chatInstructionsClear));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(container.read(chatProvider).active!.systemPrompt, isNull);
    expect(result.value, ChatInstructionsResult.cleared);
  });

  testWidgets('saving an empty field is reported as a clear', (
    WidgetTester tester,
  ) async {
    final (container, result) = await pumpSheet(tester, existing: 'Be brief.');

    await tester.enterText(find.byType(TextField), '   ');
    await tester.tap(find.text(enL10n.settingsSave));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(container.read(chatProvider).active!.systemPrompt, isNull);
    expect(result.value, ChatInstructionsResult.cleared);
  });
}

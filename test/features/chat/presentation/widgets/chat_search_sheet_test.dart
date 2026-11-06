import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/chat_search_sheet.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/l10n.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final messages = <Message>[
    const Message(text: 'The Nile is long', role: MessageRole.user),
    const Message(
      text: 'Cairo was founded in 969 by the Fatimids',
      role: MessageRole.assistant,
    ),
    const Message(
      text: 'The nile delta is fertile',
      role: MessageRole.assistant,
    ),
  ];

  Future<void> pumpSheet(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: ChatSearchSheet(messages: messages)),
      ),
    );
  }

  testWidgets('typing filters the loaded transcript', (
    WidgetTester tester,
  ) async {
    await pumpSheet(tester);

    await tester.enterText(find.byType(TextField), 'nile');
    await tester.pump();

    expect(find.textContaining('The Nile is long'), findsOneWidget);
    expect(find.textContaining('The nile delta'), findsOneWidget);
    expect(find.textContaining('Cairo was founded'), findsNothing);
    expect(find.textContaining('2 ${enL10n.searchMatches}'), findsOneWidget);
  });

  testWidgets('a query with no matches shows the empty line', (
    WidgetTester tester,
  ) async {
    await pumpSheet(tester);

    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pump();

    expect(find.text(enL10n.searchNoMatches), findsOneWidget);
  });

  testWidgets('tapping a match opens the full message', (
    WidgetTester tester,
  ) async {
    await pumpSheet(tester);

    await tester.enterText(find.byType(TextField), 'Fatimids');
    await tester.pump();
    await tester.tap(find.textContaining('Cairo was founded'));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.textContaining('Fatimids'),
      ),
      findsOneWidget,
    );
  });
}

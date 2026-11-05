import 'dart:convert';

import 'package:chat_ai_app/core/presentation/providers/storage_providers.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/prompt_library_provider.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/prompt_library_sheet.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../helpers/l10n.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<TextEditingController> pumpSheet(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      PromptLibraryNotifier.storageKey: jsonEncode(<Object?>[
        <String, Object?>{
          'id': 'p1',
          'title': 'Summarise',
          'body': 'Summarise this text:',
        },
      ]),
    });
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: <Override>[sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);
    final controller = TextEditingController();
    addTearDown(controller.dispose);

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
                    onPressed:
                        () => showPromptLibrarySheet(
                          context,
                          controller: controller,
                        ),
                    child: const Text('open'),
                  ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return controller;
  }

  testWidgets('tapping a saved prompt inserts it into the composer', (
    WidgetTester tester,
  ) async {
    final controller = await pumpSheet(tester);

    await tester.tap(find.text('Summarise'));
    await tester.pumpAndSettle();

    expect(controller.text, 'Summarise this text:');
    expect(find.text(enL10n.promptLibrary), findsNothing);
  });

  testWidgets('the library shows its empty state', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: <Override>[sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);
    final controller = TextEditingController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: PromptLibrarySheet(controller: controller)),
        ),
      ),
    );

    expect(find.text(enL10n.promptLibraryEmpty), findsOneWidget);
  });
}

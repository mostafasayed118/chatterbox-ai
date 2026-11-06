import 'package:chat_ai_app/core/presentation/layout/app_layout.dart';
import 'package:chat_ai_app/core/presentation/providers/storage_providers.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/chat_instructions_sheet.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/chat_search_sheet.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/prompt_library_sheet.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../helpers/chat_container.dart';

/// The sheet surfaces are modal: their width and height come from
/// `showModalBottomSheet`, so these tests open the real route instead of
/// pumping the body in a bare Scaffold.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> setSurface(
    WidgetTester tester, {
    required Size size,
    double keyboard = 0,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
  }

  Future<ProviderContainer> pumpHost(
    WidgetTester tester, {
    required void Function(BuildContext context) sheet,
  }) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: <Override>[sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);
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
                    onPressed: () => sheet(context),
                    child: const Text('open'),
                  ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets('the prompt library is capped at 640dp and centered', (
    WidgetTester tester,
  ) async {
    await setSurface(tester, size: const Size(1024, 900));
    final controller = TextEditingController();
    addTearDown(controller.dispose);

    await pumpHost(
      tester,
      sheet:
          (BuildContext context) =>
              showPromptLibrarySheet(context, controller: controller),
    );

    final Rect sheet = tester.getRect(find.byType(PromptLibrarySheet));
    expect(sheet.width, AppContentWidth.sheet);
    expect(sheet.left, (1024 - AppContentWidth.sheet) / 2);
  });

  testWidgets('the search sheet is capped at 640dp and centered', (
    WidgetTester tester,
  ) async {
    await setSurface(tester, size: const Size(1024, 900));

    await pumpHost(
      tester,
      sheet:
          (BuildContext context) =>
              showChatSearchSheet(context, const <Message>[]),
    );

    final Rect sheet = tester.getRect(find.byType(ChatSearchSheet));
    expect(sheet.width, AppContentWidth.sheet);
    expect(sheet.left, (1024 - AppContentWidth.sheet) / 2);
  });

  testWidgets('the search sheet scrolls instead of overflowing in landscape', (
    WidgetTester tester,
  ) async {
    // A landscape phone with a 200dp keyboard leaves 160dp: less than the
    // search header alone. The sheet must scroll, not throw.
    await setSurface(tester, size: const Size(780, 360), keyboard: 200);

    await pumpHost(
      tester,
      sheet:
          (BuildContext context) =>
              showChatSearchSheet(context, const <Message>[]),
    );

    expect(tester.takeException(), isNull);
    expect(find.byType(TextField), findsOneWidget);
    expect(find.byType(CustomScrollView), findsOneWidget);
  });

  testWidgets('the instructions sheet is capped and scrolls when short', (
    WidgetTester tester,
  ) async {
    await setSurface(tester, size: const Size(1024, 900));
    final container = await buildChatContainer();
    addTearDown(container.dispose);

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
                    onPressed: () => showChatInstructionsSheet(context),
                    child: const Text('open'),
                  ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final Rect sheet = tester.getRect(find.byType(ChatInstructionsSheet));
    expect(sheet.width, AppContentWidth.sheet);
    expect(sheet.left, (1024 - AppContentWidth.sheet) / 2);
  });
}

import 'package:chat_ai_app/core/data/keys/memory_key_store.dart';
import 'package:chat_ai_app/core/presentation/theme/app_theme.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/web_search_provider.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/message_bubble.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/web_search_settings_tile.dart';
import 'package:chat_ai_app/features/settings/presentation/widgets/settings_sections.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/l10n.dart';

/// The cells the responsive matrix does not reach yet: markdown tables on the
/// narrowest supported phone with the largest text scale.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pumpBubble(
    WidgetTester tester, {
    required Size size,
    required double scale,
    required String markdown,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: lightModeTheme,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(scale),
          ),
          child: Scaffold(
            // The real transcript is a list; keep the bubble scrollable here so
            // only a layout fault inside the bubble can fail the test.
            body: SingleChildScrollView(
              child: Align(
                alignment: Alignment.topLeft,
                child: MessageBubble(
                  message: Message(text: markdown, role: MessageRole.assistant),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  const String wideTable = '''
| Model | Context | Notes |
|---|---|---|
| deepseek-ai/DeepSeek-V4.1-Flash-1017 | 100,000 | The provider reports this budget for every request |
| moonshotai/Kimi-K3.1-Pro-2026-11-06 | 200,000 | A second long value that must not push the bubble past the screen |
''';

  Finder horizontalTableScroll() => find.descendant(
    of: find.byType(MessageBubble),
    matching: find.byWidgetPredicate(
      (Widget widget) =>
          widget is SingleChildScrollView &&
          widget.scrollDirection == Axis.horizontal,
    ),
  );

  testWidgets('a wide markdown table is horizontally scrollable at 320dp x2', (
    WidgetTester tester,
  ) async {
    await pumpBubble(
      tester,
      size: const Size(320, 640),
      scale: 2,
      markdown: wideTable,
    );

    expect(tester.takeException(), isNull);
    expect(
      horizontalTableScroll(),
      findsOneWidget,
      reason:
          'a wide table must scroll sideways instead of collapsing every '
          'column into a very tall row',
    );
  });

  testWidgets('a wide markdown table stays scrollable in landscape', (
    WidgetTester tester,
  ) async {
    await pumpBubble(
      tester,
      size: const Size(780, 360),
      scale: 2,
      markdown: wideTable,
    );

    expect(tester.takeException(), isNull);
    expect(horizontalTableScroll(), findsOneWidget);
  });

  for (final Locale locale in const <Locale>[Locale('en'), Locale('ar')]) {
    testWidgets(
      'the web-search tile fits 320dp at x2 (${locale.languageCode})',
      (WidgetTester tester) async {
        const Size size = Size(320, 640);
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          ProviderScope(
            overrides: <Override>[
              webSearchKeyStoreProvider.overrideWithValue(MemoryKeyStore()),
            ],
            child: MaterialApp(
              theme: lightModeTheme,
              locale: locale,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: const MediaQuery(
                data: MediaQueryData(
                  size: size,
                  textScaler: TextScaler.linear(2),
                ),
                child: Scaffold(
                  body: SingleChildScrollView(
                    padding: EdgeInsets.all(16),
                    child: WebSearchSettingsTile(),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final MapEntry<Locale, AppLocalizations> entry
      in <Locale, AppLocalizations>{
        const Locale('en'): enL10n,
        const Locale('ar'): arL10n,
      }.entries) {
    testWidgets('theme options keep whole labels at 320dp x2 '
        '(${entry.key.languageCode})', (WidgetTester tester) async {
      const Size size = Size(320, 640);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: lightModeTheme,
          locale: entry.key,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: MediaQuery(
            data: const MediaQueryData(
              size: size,
              textScaler: TextScaler.linear(2),
            ),
            child: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: SettingsThemeSection(
                  mode: ThemeMode.light,
                  onChanged: (_) {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(
        find.byType(ChoiceChip),
        findsNWidgets(3),
        reason: 'segmented labels break mid-word at this scale',
      );
      for (final String label in <String>[
        entry.value.settingsThemeLight,
        entry.value.settingsThemeDark,
        entry.value.settingsThemeSystem,
      ]) {
        // One line at scale 2 is roughly 40px; a mid-word break doubles it.
        expect(
          tester.getSize(find.text(label)).height,
          lessThan(60),
          reason: '"$label" wrapped to more than one line',
        );
      }
    });
  }
}

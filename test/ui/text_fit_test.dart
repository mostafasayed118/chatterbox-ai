import 'package:chat_ai_app/core/presentation/theme/app_theme.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/empty_state.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/home_app_bar.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/chat_container.dart';
import '../helpers/fake_ai_gateway.dart';
import '../helpers/l10n.dart';
import '../helpers/real_font.dart';

/// The width the audit capture ran at: 540px at 150% DPI.
const Size _k360 = Size(360, 640);

/// The text a locale renders for home and for the first starter prompt.
String _titleFor(Locale locale) =>
    locale.languageCode == 'ar' ? arL10n.homeTitle : enL10n.homeTitle;

String _firstPromptFor(Locale locale) =>
    locale.languageCode == 'ar' ? arL10n.emptyPromptOne : enL10n.emptyPromptOne;

/// Pumps [home] at 360dp with the real provider stack, minus every port.
Future<ProviderContainer> _pump(
  WidgetTester tester,
  Widget home, {
  required Locale locale,
  double scale = 1,
}) async {
  tester.view.physicalSize = _k360;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final ProviderContainer container = await buildChatContainer(
    gateway: FakeAiGateway(models: FakeAiGateway.widgetModels),
  );
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        locale: locale,
        theme: lightModeTheme,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder:
            (BuildContext context, Widget? child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child ?? const SizedBox.shrink(),
            ),
        home: home,
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  return container;
}

/// The laid-out paragraph behind [finder], with the assertions every fit probe
/// here shares: one line, an ellipsis escape hatch, and no ellipsis in use.
RenderParagraph _fitted(WidgetTester tester, Finder finder, String text) {
  expect(finder, findsOneWidget, reason: 'the label "$text" is missing');
  final Text widget = tester.widget<Text>(finder);
  expect(widget.maxLines, 1, reason: 'a one-line label cannot reflow');
  expect(
    widget.overflow,
    TextOverflow.ellipsis,
    reason: 'the escape hatch is an ellipsis, never a hard clip',
  );
  final RenderParagraph paragraph = tester.renderObject<RenderParagraph>(
    finder,
  );
  expect(
    paragraph.text.toPlainText(),
    text,
    reason: 'the visible text must be the whole string',
  );
  return paragraph;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Without this the engine measures with the test font's square ems and the
  // fit assertions below would describe a layout no device has.
  setUpAll(loadRealRoboto);

  group('the home brand at 360dp', () {
    for (final Locale locale in const <Locale>[Locale('en'), Locale('ar')]) {
      testWidgets(
        'the app-bar title is not ellipsised (${locale.languageCode})',
        (WidgetTester tester) async {
          await _pump(
            tester,
            const Scaffold(appBar: HomeAppBar()),
            locale: locale,
          );

          // Finding 7: three 48dp actions plus a 32dp logo and its 10dp gap left
          // the 20/w700 name less room than it needs, so it truncated to
          // "ChatterBox…" in English and "…ChatterBox" in Arabic.
          final String title = _titleFor(locale);
          final RenderParagraph paragraph = _fitted(
            tester,
            find.text(title),
            title,
          );
          expect(
            paragraph.didExceedMaxLines,
            isFalse,
            reason:
                'the brand must fit the app bar at 360dp '
                '(${locale.languageCode})',
          );
          // It is the theme's own title role, in the readability ink.
          final ThemeData theme = Theme.of(tester.element(find.text(title)));
          final TextStyle style = tester.widget<Text>(find.text(title)).style!;
          expect(style.fontSize, theme.textTheme.titleLarge!.fontSize);
          expect(style.fontWeight, theme.textTheme.titleLarge!.fontWeight);
          expect(style.color, theme.colorScheme.onSurface);
        },
      );
    }

    testWidgets('the title owns the whole toolbar slot', (
      WidgetTester tester,
    ) async {
      await _pump(
        tester,
        const Scaffold(appBar: HomeAppBar()),
        locale: const Locale('en'),
      );

      // The regression, stated as geometry: the logo is what took the room, so
      // no image may sit in the bar and the title must start at the bar's own
      // title padding instead of behind a 32dp mark plus a 10dp gap.
      expect(
        find.descendant(of: find.byType(AppBar), matching: find.byType(Image)),
        findsNothing,
        reason: 'the brand is the title on this screen, not a logo plus title',
      );
      final Rect bar = tester.getRect(find.byType(AppBar));
      final Rect title = tester.getRect(find.text(enL10n.homeTitle));
      expect(
        title.left - bar.left,
        moreOrLessEquals(16),
        reason:
            'a leading mark would push the title to 26dp; it starts at the '
            '16dp title padding, so the whole slot is the brand\'s',
      );
    });
  });

  group('the first starter prompt at 360dp', () {
    for (final Locale locale in const <Locale>[Locale('en'), Locale('ar')]) {
      testWidgets('the chip label fits (${locale.languageCode})', (
        WidgetTester tester,
      ) async {
        await _pump(
          tester,
          Scaffold(body: EmptyState(onPromptSelected: (_) {})),
          locale: locale,
        );

        final String prompt = _firstPromptFor(locale);
        final RenderParagraph paragraph = _fitted(
          tester,
          find.text(prompt),
          prompt,
        );
        // The chip showing "Explain quantum computing simp" and cutting the
        // rest is what this pins: the label is laid out on one line by the
        // chip, so it must fit or ellipsise, never clip mid-word.
        expect(
          paragraph.didExceedMaxLines,
          isFalse,
          reason:
              'the first prompt must fit its chip at 360dp '
              '(${locale.languageCode})',
        );
        expect(tester.takeException(), isNull);
      });
    }

    test('the English prompt is the shortened copy', () {
      // Arabic keeps its own string; only the long English one was trimmed.
      expect(enL10n.emptyPromptOne, 'Explain quantum computing');
      expect(arL10n.emptyPromptOne, 'اشرح الحوسبة الكمية ببساطة');
    });
  });
}

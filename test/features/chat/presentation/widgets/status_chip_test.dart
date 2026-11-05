import 'package:chat_ai_app/core/ai/domain/ai_model.dart';
import 'package:chat_ai_app/core/presentation/theme/app_theme.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/home_app_bar.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/status_chip.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/chat_container.dart';
import '../../../../helpers/fake_ai_gateway.dart';
import '../../../../helpers/l10n.dart';

Future<void> _pumpChip(WidgetTester tester, FakeAiGateway gateway) async {
  final ProviderContainer container = await buildChatContainer(
    gateway: gateway,
  );

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: lightModeTheme,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(body: StatusChip()),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

Future<void> _pumpAppBar(
  WidgetTester tester,
  ProviderContainer container, {
  required Size size,
  required Locale locale,
  required double textScaler,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;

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
              ).copyWith(textScaler: TextScaler.linear(textScaler)),
              child: child!,
            ),
        home: const Scaffold(appBar: HomeAppBar()),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('an empty model list reads offline', (tester) async {
    await _pumpChip(tester, FakeAiGateway(models: const <AiModel>[]));

    expect(find.text(enL10n.offline), findsOneWidget);
    expect(find.text(enL10n.online), findsNothing);
  });

  testWidgets('served models read online', (tester) async {
    await _pumpChip(tester, FakeAiGateway(models: FakeAiGateway.widgetModels));

    expect(find.text(enL10n.online), findsOneWidget);
    expect(find.text(enL10n.offline), findsNothing);

    final Finder labelFinder = find.text(enL10n.online);
    final ThemeData theme = Theme.of(tester.element(labelFinder));
    expect(
      tester.widget<Text>(labelFinder).style,
      theme.textTheme.labelMedium!.copyWith(
        color: theme.extension<ChatPalette>()!.online,
      ),
      reason: 'the chip is a label, sized by the labelMedium role',
    );
  });

  testWidgets('the app bar survives the longest status label at 320dp', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    // An empty model list is the offline state, which carries the longest
    // label ("Unavailable" / "غير متاح").
    final ProviderContainer container = await buildChatContainer(
      gateway: FakeAiGateway(models: const <AiModel>[]),
    );

    for (final Locale locale in const <Locale>[Locale('en'), Locale('ar')]) {
      for (final Size size in const <Size>[Size(320, 640), Size(360, 640)]) {
        for (final double scale in const <double>[1, 2]) {
          await _pumpAppBar(
            tester,
            container,
            size: size,
            locale: locale,
            textScaler: scale,
          );

          expect(
            tester.takeException(),
            isNull,
            reason: '${locale.languageCode} at $size with text scale $scale',
          );
          final String label =
              locale.languageCode == 'ar' ? arL10n.offline : enL10n.offline;
          final Text text = tester.widget<Text>(find.text(label));
          expect(text.maxLines, 1);
          expect(text.overflow, TextOverflow.ellipsis);
          if (scale == 1) {
            // "Unavailable" fits the 150px cap with ~2px to spare. This pins
            // that it is *not* already ellipsised at the normal scale: the
            // ellipsis is the large-text escape hatch, not the default look.
            final RenderParagraph paragraph = tester
                .renderObject<RenderParagraph>(find.text(label));
            expect(
              paragraph.didExceedMaxLines,
              isFalse,
              reason: 'the status label must not ellipsise at 1.0',
            );
          }
        }
      }
    }
  });
}

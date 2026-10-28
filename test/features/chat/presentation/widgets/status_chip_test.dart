import 'package:chat_ai_app/core/ai/domain/ai_model.dart';
import 'package:chat_ai_app/core/presentation/theme/app_theme.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/status_chip.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/chat_container.dart';
import '../../../../helpers/fake_ai_service.dart';
import '../../../../helpers/l10n.dart';

Future<void> _pumpChip(WidgetTester tester, FakeAiService fake) async {
  final ProviderContainer container = await buildChatContainer(fake: fake);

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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('an empty model list reads offline', (tester) async {
    await _pumpChip(tester, FakeAiService(models: const <AiModel>[]));

    expect(find.text(enL10n.offline), findsOneWidget);
    expect(find.text(enL10n.online), findsNothing);
  });

  testWidgets('served models read online', (tester) async {
    await _pumpChip(tester, FakeAiService(models: FakeAiService.widgetModels));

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
}

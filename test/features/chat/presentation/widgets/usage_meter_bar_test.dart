import 'package:chat_ai_app/core/ai/domain/advanced_settings.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/advanced_settings_provider.dart';
import 'package:chat_ai_app/core/storage/presentation/providers/settings_repository_provider.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/usage_meter.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/usage_meter_bar.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/fake_settings_repository.dart';
import '../../../../helpers/l10n.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<ProviderContainer> pumpBar(
    WidgetTester tester, {
    UsageSnapshot? usage,
    Locale locale = const Locale('en'),
  }) async {
    final settings = FakeSettingsRepository(<String, Object?>{
      AdvancedSettingsNotifier.storageKey:
          const AdvancedSettings(contextBudgetTokens: 100000).toJson(),
    });
    final container = ProviderContainer(
      overrides: <Override>[
        settingsRepositoryProvider.overrideWithValue(settings),
      ],
    );
    addTearDown(container.dispose);
    if (usage != null) {
      container
          .read(usageMeterProvider.notifier)
          .report(
            promptTokens: usage.promptTokens,
            completionTokens: usage.completionTokens,
          );
    }
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(body: UsageMeterBar()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    return container;
  }

  testWidgets('hides itself until a request reports usage', (
    WidgetTester tester,
  ) async {
    await pumpBar(tester);

    expect(find.byType(Text), findsNothing);
  });

  testWidgets('shows the prompt, budget and reply counts', (
    WidgetTester tester,
  ) async {
    await pumpBar(tester, usage: (promptTokens: 12345, completionTokens: 845));

    expect(find.textContaining('12.3K / 100.0K · 845'), findsOneWidget);
    expect(find.textContaining(enL10n.usageContext), findsOneWidget);
  });

  testWidgets('Arabic keeps the token numbers in one LTR run', (
    WidgetTester tester,
  ) async {
    await pumpBar(
      tester,
      usage: (promptTokens: 64, completionTokens: 22),
      locale: const Locale('ar'),
    );

    final Finder summary = find.text('64 / 100.0K · 22');
    expect(summary, findsOneWidget);
    expect(Directionality.of(tester.element(summary)), TextDirection.ltr);
    expect(find.text(arL10n.usageContext), findsOneWidget);
  });
}

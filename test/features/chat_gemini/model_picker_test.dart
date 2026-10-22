import 'dart:async';

import 'package:chat_ai_app/core/ai/ai_model.dart';
import 'package:chat_ai_app/core/ai/ai_providers.dart';
import 'package:chat_ai_app/core/ai/ai_service.dart';
import 'package:chat_ai_app/features/chat_gemini/widgets/model_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_ai_service.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';

Future<ProviderContainer> _pumpPicker(
  WidgetTester tester,
  FakeAiService fake,
) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  final ProviderContainer container = ProviderContainer(
    overrides: <Override>[
      sharedPreferencesProvider.overrideWithValue(prefs),
      aiServiceProvider.overrideWithValue(fake),
    ],
  );
  addTearDown(container.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: ModelPicker()),
      ),
    ),
  );
  return container;
}

void main() {
  group('ModelPicker', () {
    testWidgets('shows a spinner while the models load', (tester) async {
      final Completer<List<AiModel>> gate = Completer<List<AiModel>>();
      await _pumpPicker(tester, FakeAiService(modelsGate: gate));

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byType(DropdownButton<String>), findsNothing);
    });

    testWidgets('shows a key icon when no api key is configured', (
      tester,
    ) async {
      await _pumpPicker(
        tester,
        FakeAiService(
          error: const AiException(AiErrorType.notConfigured, 'no key'),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.byIcon(Icons.key_off_outlined), findsOneWidget);
      expect(find.byIcon(Icons.cloud_off_outlined), findsNothing);
    });

    testWidgets('shows an offline icon for any other failure', (tester) async {
      await _pumpPicker(
        tester,
        FakeAiService(
          error: const AiException(AiErrorType.network, 'no network'),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.byIcon(Icons.cloud_off_outlined), findsOneWidget);
      expect(find.byIcon(Icons.key_off_outlined), findsNothing);
    });

    testWidgets('shows an offline icon when the provider serves no models', (
      tester,
    ) async {
      await _pumpPicker(tester, FakeAiService(models: const <AiModel>[]));
      await tester.pump();
      await tester.pump();

      expect(find.byIcon(Icons.cloud_off_outlined), findsOneWidget);
      expect(find.byType(DropdownButton<String>), findsNothing);
    });

    testWidgets('lists the models and stores the picked one', (tester) async {
      final ProviderContainer container = await _pumpPicker(
        tester,
        FakeAiService(models: FakeAiService.widgetModels),
      );
      await tester.pump();
      await tester.pump();

      expect(find.byType(DropdownButton<String>), findsOneWidget);
      expect(container.read(selectedModelProvider), AiModel.defaultId);

      await tester.tap(find.byType(DropdownButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('GLM').last);
      await tester.pumpAndSettle();

      expect(container.read(selectedModelProvider), 'zai-org/GLM-5.3-Flash');
    });
  });
}

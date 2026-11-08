import 'dart:async';

import 'package:chat_ai_app/core/ai/domain/ai_error.dart';
import 'package:chat_ai_app/core/ai/domain/ai_model.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/ai_providers.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/model_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../helpers/chat_container.dart';
import '../../../../helpers/fake_ai_gateway.dart';
import '../../../../helpers/l10n.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';

Future<ProviderContainer> _pumpPicker(
  WidgetTester tester,
  FakeAiGateway gateway, {
  SharedPreferences? prefs,
}) async {
  final ProviderContainer container = await buildChatContainer(
    gateway: gateway,
    prefs: prefs,
  );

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
      await _pumpPicker(tester, FakeAiGateway(modelsGate: gate));

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byType(DropdownButton<String>), findsNothing);
    });

    testWidgets('shows a key icon when no api key is configured', (
      tester,
    ) async {
      await _pumpPicker(
        tester,
        FakeAiGateway(
          error: const AiErrorException(
            AiError(AiErrorKind.notConfigured, message: 'no key'),
          ),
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
        FakeAiGateway(
          error: const AiErrorException(
            AiError(AiErrorKind.network, message: 'no network'),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.byIcon(Icons.cloud_off_outlined), findsOneWidget);
      expect(find.byIcon(Icons.key_off_outlined), findsNothing);
    });

    testWidgets('an empty model list offers a retry that refetches', (
      tester,
    ) async {
      final FakeAiGateway gateway = FakeAiGateway(models: const <AiModel>[]);
      await _pumpPicker(tester, gateway);
      await tester.pump();
      await tester.pump();

      expect(find.byIcon(Icons.cloud_off_outlined), findsOneWidget);
      expect(find.byTooltip(enL10n.retry), findsOneWidget);
      expect(find.byType(DropdownButton<String>), findsNothing);

      final int before = gateway.listModelsCalls;
      await tester.tap(find.byTooltip(enL10n.retry));
      await tester.pump();

      expect(
        gateway.listModelsCalls,
        before + 1,
        reason: 'the retry must actually refetch the list',
      );
    });

    testWidgets('lists the models and stores the picked one', (tester) async {
      final ProviderContainer container = await _pumpPicker(
        tester,
        FakeAiGateway(models: FakeAiGateway.widgetModels),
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

    testWidgets('a failed model write shows persistence feedback', (
      tester,
    ) async {
      final container = await _pumpPicker(
        tester,
        FakeAiGateway(models: FakeAiGateway.widgetModels),
        prefs: _RefusingPreferences(),
      );
      await tester.pump();
      await tester.pump();

      await tester.tap(find.byType(DropdownButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('GLM').last);
      await tester.pump();

      expect(find.text(enL10n.persistenceFailed), findsOneWidget);
      expect(
        container.read(selectedModelProvider),
        'zai-org/GLM-5.3-Flash',
        reason: 'the in-memory choice still serves the current session',
      );

      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
    });

    testWidgets('marks a vision and reasoning model with capability icons', (
      tester,
    ) async {
      await _pumpPicker(
        tester,
        FakeAiGateway(
          models: const <AiModel>[
            AiModel(
              id: 'smart',
              displayName: 'Smart',
              supportsVision: true,
              supportsReasoning: true,
            ),
          ],
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.byIcon(Icons.visibility_outlined), findsOneWidget);
      expect(find.byIcon(Icons.psychology_outlined), findsOneWidget);
      expect(find.byTooltip(enL10n.modelCapabilityVision), findsOneWidget);
      expect(find.byTooltip(enL10n.modelCapabilityReasoning), findsOneWidget);
    });

    testWidgets('shows no capability icons for a plain model', (tester) async {
      await _pumpPicker(
        tester,
        FakeAiGateway(
          models: const <AiModel>[AiModel(id: 'plain', displayName: 'Plain')],
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.byType(DropdownButton<String>), findsOneWidget);
      expect(find.byIcon(Icons.visibility_outlined), findsNothing);
      expect(find.byIcon(Icons.psychology_outlined), findsNothing);
      expect(find.byTooltip(enL10n.modelCapabilityVision), findsNothing);
      expect(find.byTooltip(enL10n.modelCapabilityReasoning), findsNothing);
    });
  });
}

/// Preferences whose platform writes are always refused.
class _RefusingPreferences implements SharedPreferences {
  final Map<String, Object> _values = <String, Object>{};

  @override
  Object? get(String key) => _values[key];

  @override
  String? getString(String key) => _values[key] as String?;

  @override
  Set<String> getKeys() => Set<String>.from(_values.keys);

  @override
  bool containsKey(String key) => _values.containsKey(key);

  @override
  Future<bool> setString(String key, String value) async => false;

  @override
  Future<bool> remove(String key) async => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

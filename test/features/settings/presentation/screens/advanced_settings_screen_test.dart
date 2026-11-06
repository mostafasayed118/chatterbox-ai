import 'package:chat_ai_app/core/ai/domain/advanced_settings.dart';
import 'package:chat_ai_app/core/ai/domain/context_budget.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/advanced_settings_provider.dart';
import 'package:chat_ai_app/core/presentation/layout/app_layout.dart';
import 'package:chat_ai_app/core/storage/presentation/providers/settings_repository_provider.dart';
import 'package:chat_ai_app/features/settings/presentation/screens/advanced_settings_screen.dart';
import 'package:chat_ai_app/features/settings/presentation/widgets/advanced_settings_tile.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/fake_settings_repository.dart';

Future<void> _pumpScreen(
  WidgetTester tester,
  FakeSettingsRepository repository, {
  Size size = const Size(1000, 2400),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        settingsRepositoryProvider.overrideWithValue(repository),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: AdvancedSettingsScreen(),
      ),
    ),
  );
  // One frame for the notifier to load, one for the form to build.
  await tester.pump();
  await tester.pump();
}

String _field(WidgetTester tester, String key) {
  return tester
      .widget<TextField>(find.byKey(Key('advanced-$key')))
      .controller!
      .text;
}

AdvancedSettings? _stored(FakeSettingsRepository repository) {
  final Object? raw = repository.values[AdvancedSettingsNotifier.storageKey];
  if (raw is! Map) return null;
  return AdvancedSettings.fromJson(Map<String, Object?>.from(raw));
}

void main() {
  testWidgets('the default form shows every default value', (
    WidgetTester tester,
  ) async {
    final repository = FakeSettingsRepository();
    await _pumpScreen(tester, repository);

    expect(_field(tester, 'context'), '100000');
    expect(_field(tester, 'maxTokens'), '4096');
    expect(_field(tester, 'temperature'), isEmpty);
    expect(_field(tester, 'topP'), isEmpty);
    expect(_field(tester, 'seed'), isEmpty);
    expect(_field(tester, 'stop'), isEmpty);
    expect(_field(tester, 'timeout'), '300');
    expect(_field(tester, 'retries'), '3');
    expect(_field(tester, 'maxInput'), '1000000');
    expect(_field(tester, 'systemPromptMax'), '200000');
    expect(_field(tester, 'attachmentsPerMessage'), '10');
    expect(_field(tester, 'maxAttachmentMb'), '25');
    expect(_field(tester, 'totalAttachmentMb'), '50');
    expect(_field(tester, 'textFileMb'), '10');
    expect(_field(tester, 'pdfOcrPages'), '10');
    expect(_field(tester, 'imageMaxDimension'), '2048');
    expect(_field(tester, 'transcriptionModel'), 'whisper-1');
    expect(_field(tester, 'transcriptionLanguage'), 'ar');
    expect(_field(tester, 'videoFrames'), '3');

    final DropdownButton<ContextPolicy> policy = tester
        .widget<DropdownButton<ContextPolicy>>(
          find.byType(DropdownButton<ContextPolicy>),
        );
    expect(policy.value, ContextPolicy.auto);
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isTrue,
    );
  });

  testWidgets('caps the form at 720dp and centers it on a tablet', (
    WidgetTester tester,
  ) async {
    await _pumpScreen(
      tester,
      FakeSettingsRepository(),
      size: const Size(1024, 1400),
    );

    final Rect list = tester.getRect(find.byType(ListView));
    expect(list.width, AppContentWidth.settings);
    expect(list.left, (1024 - AppContentWidth.settings) / 2);
  });

  testWidgets('save persists every edited value', (WidgetTester tester) async {
    final repository = FakeSettingsRepository();
    await _pumpScreen(tester, repository);

    await tester.enterText(find.byKey(const Key('advanced-maxTokens')), '8192');
    await tester.enterText(
      find.byKey(const Key('advanced-temperature')),
      '0.7',
    );
    await tester.enterText(find.byKey(const Key('advanced-topP')), '0.9');
    await tester.enterText(find.byKey(const Key('advanced-seed')), '42');
    await tester.enterText(find.byKey(const Key('advanced-stop')), 'END\nSTOP');
    await tester.enterText(find.byKey(const Key('advanced-timeout')), '600');
    await tester.enterText(find.byKey(const Key('advanced-retries')), '5');
    await tester.enterText(
      find.byKey(const Key('advanced-maxInput')),
      '250000',
    );
    await tester.enterText(
      find.byKey(const Key('advanced-systemPromptMax')),
      '50000',
    );
    await tester.enterText(
      find.byKey(const Key('advanced-attachmentsPerMessage')),
      '4',
    );
    await tester.enterText(
      find.byKey(const Key('advanced-maxAttachmentMb')),
      '40',
    );
    await tester.enterText(
      find.byKey(const Key('advanced-totalAttachmentMb')),
      '80',
    );
    await tester.enterText(find.byKey(const Key('advanced-textFileMb')), '20');
    await tester.enterText(find.byKey(const Key('advanced-pdfOcrPages')), '20');
    await tester.enterText(
      find.byKey(const Key('advanced-imageMaxDimension')),
      '1024',
    );
    await tester.tap(find.byType(DropdownButton<ContextPolicy>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Full').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(SwitchListTile));
    await tester.pump();

    await tester.tap(find.byKey(const Key('advanced-save')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final AdvancedSettings? saved = _stored(repository);
    expect(saved, isNotNull);
    expect(saved!.contextPolicy, ContextPolicy.full);
    expect(saved.maxTokens, 8192);
    expect(saved.temperature, 0.7);
    expect(saved.topP, 0.9);
    expect(saved.seed, 42);
    expect(saved.stop, <String>['END', 'STOP']);
    expect(saved.requestTimeoutSeconds, 600);
    expect(saved.retryAttempts, 5);
    expect(saved.maxInputChars, 250000);
    expect(saved.systemPromptMaxChars, 50000);
    expect(saved.showTrimNotice, isFalse);
    expect(saved.attachmentsPerMessage, 4);
    expect(saved.maxAttachmentBytes, 40 * 1024 * 1024);
    expect(saved.totalAttachmentBytes, 80 * 1024 * 1024);
    expect(saved.textFileBytes, 20 * 1024 * 1024);
    expect(saved.pdfOcrPages, 20);
    expect(saved.imageMaxDimension, 1024);
  });

  testWidgets('an out-of-range value shows an inline error and is not saved', (
    WidgetTester tester,
  ) async {
    final repository = FakeSettingsRepository();
    await _pumpScreen(tester, repository);

    await tester.enterText(find.byKey(const Key('advanced-context')), '100');
    await tester.tap(find.byKey(const Key('advanced-save')));
    await tester.pump();

    expect(
      find.text('Enter a value between 4000 and 1000000.'),
      findsOneWidget,
    );
    expect(_stored(repository), isNull);
  });

  testWidgets('a non-numeric value shows the number error', (
    WidgetTester tester,
  ) async {
    final repository = FakeSettingsRepository();
    await _pumpScreen(tester, repository);

    await tester.enterText(find.byKey(const Key('advanced-maxTokens')), 'many');
    await tester.tap(find.byKey(const Key('advanced-save')));
    await tester.pump();

    expect(find.text('Enter a valid number.'), findsOneWidget);
    expect(_stored(repository), isNull);
  });

  testWidgets('an attachment limit below one megabyte is rejected', (
    WidgetTester tester,
  ) async {
    final repository = FakeSettingsRepository();
    await _pumpScreen(tester, repository);

    await tester.enterText(
      find.byKey(const Key('advanced-maxAttachmentMb')),
      '0',
    );
    await tester.tap(find.byKey(const Key('advanced-save')));
    await tester.pump();

    expect(find.text('Enter a value between 1 and 100.'), findsOneWidget);
    expect(_stored(repository), isNull);
  });

  testWidgets('reset restores and persists the defaults', (
    WidgetTester tester,
  ) async {
    final repository = FakeSettingsRepository(<String, Object?>{
      AdvancedSettingsNotifier.storageKey:
          const AdvancedSettings(
            maxTokens: 8192,
            showTrimNotice: false,
          ).toJson(),
    });
    await _pumpScreen(tester, repository);

    expect(_field(tester, 'maxTokens'), '8192');

    await tester.tap(find.byKey(const Key('advanced-reset')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(_field(tester, 'maxTokens'), '4096');
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isTrue,
    );
    expect(_stored(repository)!.maxTokens, 4096);
  });

  testWidgets('the settings tile opens the advanced screen', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          settingsRepositoryProvider.overrideWithValue(
            FakeSettingsRepository(),
          ),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: AdvancedSettingsTile()),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byType(ListTile));
    await tester.pump();
    await tester.pump();

    expect(find.byType(AdvancedSettingsScreen), findsOneWidget);
  });
}

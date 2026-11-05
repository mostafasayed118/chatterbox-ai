import 'package:chat_ai_app/core/data/keys/memory_key_store.dart';
import 'package:chat_ai_app/core/presentation/providers/storage_providers.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/web_search_provider.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/web_search_settings_tile.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../helpers/l10n.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<(ProviderContainer, MemoryKeyStore)> pumpTile(
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    final store = MemoryKeyStore();
    final container = ProviderContainer(
      overrides: <Override>[
        sharedPreferencesProvider.overrideWithValue(prefs),
        webSearchKeyStoreProvider.overrideWithValue(store),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: WebSearchSettingsTile()),
        ),
      ),
    );
    await tester.pump();
    return (container, store);
  }

  testWidgets('saving a key stores it and confirms with a toast', (
    WidgetTester tester,
  ) async {
    final (container, store) = await pumpTile(tester);
    expect(find.text(enL10n.webSearchKeyMissing), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'bsa-test-key');
    await tester.tap(find.text(enL10n.settingsSave));
    await tester.pump();
    await tester.pump();

    expect(store.value, 'bsa-test-key');
    expect(container.read(webSearchConfiguredProvider), isTrue);
    expect(find.text(enL10n.webSearchKeySaved), findsOneWidget);
    expect(find.text(enL10n.webSearchKeyConfigured), findsOneWidget);
  });

  testWidgets('removing the key clears it and confirms', (
    WidgetTester tester,
  ) async {
    final (container, store) = await pumpTile(tester);
    await tester.enterText(find.byType(TextField), 'bsa-test-key');
    await tester.tap(find.text(enL10n.settingsSave));
    await tester.pump();
    await tester.pump();

    await tester.tap(find.text(enL10n.settingsClearKey));
    await tester.pump();
    await tester.pump();

    expect(store.value, isNull);
    expect(container.read(webSearchConfiguredProvider), isFalse);
    expect(find.text(enL10n.webSearchKeyRemoved), findsOneWidget);
    expect(find.text(enL10n.webSearchKeyMissing), findsOneWidget);
  });
}

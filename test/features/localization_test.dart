import 'package:chat_ai_app/core/ai/ai_service.dart';
import 'package:chat_ai_app/core/storage/storage_providers.dart';
import 'package:chat_ai_app/core/theme/app_theme.dart';
import 'package:chat_ai_app/features/chat/screens/home_screen.dart';
import 'package:chat_ai_app/features/settings/locale_provider.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations_ar.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/chat_container.dart';
import '../helpers/fake_ai_service.dart';

/// Proves the Arabic locale is wired end to end: the delegates resolve, the
/// copy is Arabic, and the layout flips to RTL.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<ProviderContainer> pump(
    WidgetTester tester, {
    required Locale locale,
  }) async {
    tester.view.physicalSize = const Size(1000, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = await buildChatContainer();

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: locale,
          theme: lightModeTheme,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const HomeScreen(),
        ),
      ),
    );
    await tester.pump();
    return container;
  }

  test('both locales are actually generated', () {
    expect(AppLocalizations.supportedLocales, contains(const Locale('ar')));
    expect(AppLocalizations.supportedLocales, contains(const Locale('en')));
    // English must be first: it is the fallback for unsupported locales.
    expect(AppLocalizations.supportedLocales.first, const Locale('en'));

    expect(AppLocalizationsAr().homeTitle, isNotEmpty);
    expect(
      AppLocalizationsAr().sendMessage,
      isNot(AppLocalizationsEn().sendMessage),
    );
  });

  test('the privacy and theme strings are localized in both locales', () {
    final AppLocalizationsEn en = AppLocalizationsEn();
    final AppLocalizationsAr ar = AppLocalizationsAr();

    expect(en.privacyPolicyLocation, isNotEmpty);
    expect(ar.privacyPolicyLocation, isNotEmpty);
    expect(ar.privacyPolicyLocation, isNot(en.privacyPolicyLocation));
    expect(en.settingsThemeSystem, isNotEmpty);
    expect(ar.settingsThemeSystem, isNotEmpty);
  });

  test('the model capability labels are localized in both locales', () {
    final AppLocalizationsEn en = AppLocalizationsEn();
    final AppLocalizationsAr ar = AppLocalizationsAr();

    expect(en.modelCapabilityVision, isNotEmpty);
    expect(ar.modelCapabilityVision, isNotEmpty);
    expect(ar.modelCapabilityVision, isNot(en.modelCapabilityVision));
    expect(en.modelCapabilityReasoning, isNotEmpty);
    expect(ar.modelCapabilityReasoning, isNotEmpty);
    expect(ar.modelCapabilityReasoning, isNot(en.modelCapabilityReasoning));
  });

  testWidgets('the Arabic UI renders Arabic copy, not English', (tester) async {
    await pump(tester, locale: const Locale('ar'));

    final ar = AppLocalizationsAr();
    expect(find.text(ar.emptyTitle), findsOneWidget);
    expect(find.text(ar.messageHint), findsOneWidget);
    // The English copy must be gone.
    expect(find.text(AppLocalizationsEn().emptyTitle), findsNothing);
  });

  testWidgets('Arabic flips the layout to RTL', (tester) async {
    await pump(tester, locale: const Locale('ar'));

    final direction = Directionality.of(
      tester.element(find.byType(HomeScreen)),
    );
    expect(direction, TextDirection.rtl);
  });

  testWidgets('English stays LTR', (tester) async {
    await pump(tester, locale: const Locale('en'));

    final direction = Directionality.of(
      tester.element(find.byType(HomeScreen)),
    );
    expect(direction, TextDirection.ltr);
  });

  testWidgets('a provider failure is shown in Arabic', (tester) async {
    tester.view.physicalSize = const Size(1000, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final fake = FakeAiService(
      models: FakeAiService.widgetModels,
      error: const AiException(AiErrorType.server, 'the model exploded'),
    );
    final container = await buildChatContainer(fake: fake);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: const Locale('ar'),
          theme: lightModeTheme,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const HomeScreen(),
        ),
      ),
    );
    await tester.pump();

    await tester.enterText(find.byType(TextField), 'مرحبا');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.send));
    await tester.pump();
    await tester.pump();

    // The localized Arabic error, never the raw English provider text.
    expect(find.text(AppLocalizationsAr().errorServer), findsOneWidget);
    expect(find.text('the model exploded'), findsNothing);
  });

  testWidgets('a saved Arabic locale is restored on the next launch', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();

    final first = ProviderContainer(
      overrides: <Override>[sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(first.dispose);
    await first.read(localeProvider.notifier).select(const Locale('ar'));
    expect(first.read(localeProvider), const Locale('ar'));

    final second = ProviderContainer(
      overrides: <Override>[sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(second.dispose);
    expect(second.read(localeProvider), const Locale('ar'));

    await second.read(localeProvider.notifier).select(null);
    expect(second.read(localeProvider), isNull);
    expect(prefs.getString(LocaleNotifier.storageKey), isNull);
  });
}

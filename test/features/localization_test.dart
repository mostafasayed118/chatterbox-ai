import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:chat_ai_app/core/ai/domain/ai_error.dart';
import 'package:chat_ai_app/core/presentation/providers/storage_providers.dart';
import 'package:chat_ai_app/core/presentation/theme/app_theme.dart';
import 'package:chat_ai_app/features/chat/presentation/screens/home_screen.dart';
import 'package:chat_ai_app/features/settings/presentation/providers/locale_provider.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations_ar.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

import '../helpers/chat_container.dart';
import '../helpers/fake_ai_gateway.dart';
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

  test('the onboarding key strings are localized in both locales', () {
    final AppLocalizationsEn en = AppLocalizationsEn();
    final AppLocalizationsAr ar = AppLocalizationsAr();

    expect(en.onboardingKeyTitle, isNotEmpty);
    expect(ar.onboardingKeyTitle, isNot(en.onboardingKeyTitle));
    expect(ar.onboardingKeyAction, isNot(en.onboardingKeyAction));
    expect(ar.onboardingLater, isNot(en.onboardingLater));
    expect(ar.onboardingKeyRequired, isNot(en.onboardingKeyRequired));
    expect(ar.onboardingKeyInvalid, isNot(en.onboardingKeyInvalid));
    expect(ar.settingsSavedForSession, isNot(en.settingsSavedForSession));
  });

  test('every string added in this wave is non-empty in Arabic', () {
    final AppLocalizationsAr ar = AppLocalizationsAr();

    final List<String> added = <String>[
      ar.onboardingKeyTitle,
      ar.onboardingKeyAction,
      ar.onboardingLater,
      ar.onboardingKeyRequired,
      ar.onboardingKeyInvalid,
      ar.regenerate,
      ar.editMessage,
      ar.settingsSystemPrompt,
      ar.settingsSystemPromptLabel,
      ar.settingsSystemPromptHelp(4000),
      ar.settingsSystemPromptSave,
      ar.settingsSystemPromptClear,
      ar.settingsSystemPromptSaved,
      ar.settingsSystemPromptCleared,
      ar.settingsMaxTokens,
      ar.settingsMaxTokensHelp,
      ar.renameConversation,
      ar.conversationTitleLabel,
      ar.exportConversation,
      ar.settingsSavedForSession,
      ar.copyFailed,
    ];

    for (final String value in added) {
      expect(value, isNotEmpty);
    }
  });

  test('every localization key exists in both ARB files', () {
    Set<String> keys(String path) {
      final Object? decoded = jsonDecode(File(path).readAsStringSync());
      return (decoded! as Map<String, dynamic>).keys.toSet();
    }

    expect(
      keys('lib/l10n/app_ar.arb'),
      keys('lib/l10n/app_en.arb'),
      reason: 'EN and AR must always carry the same keys',
    );
    expect(
      keys('lib/l10n/app_en.arb'),
      isNot(contains('toggleDarkMode')),
      reason: 'the app-bar theme toggle is gone, so its string is gone too',
    );
  });

  test('the polish copy is pinned in both locales', () {
    final AppLocalizationsEn en = AppLocalizationsEn();
    final AppLocalizationsAr ar = AppLocalizationsAr();

    expect(en.messageHint, 'Message');
    expect(ar.messageHint, 'رسالة');
    expect(en.online, 'Ready');
    expect(ar.online, 'جاهز');
    expect(en.offline, 'Unavailable');
    expect(ar.offline, 'غير متاح');
    expect(ar.reminderDescription, 'تذكير بسيط يفتحلك الشات مرة كل يوم.');
    expect(
      ar.errorNetwork,
      'الطلب مش قادر يوصل للموديل. اتأكد من الاتصال وجرّب تاني.',
    );
    expect(ar.settingsApiKeyConfigured, 'المفتاح متظبط');
    expect(ar.noConversations, 'مفيش محادثات لسه');
    expect(
      ar.deleteAllChatsConfirmBody,
      'هيتم حذف كل المحادثات المحفوظة. مش هينفع ترجع تاني.',
    );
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

  test('the system prompt strings are localized in both locales', () {
    final AppLocalizationsEn en = AppLocalizationsEn();
    final AppLocalizationsAr ar = AppLocalizationsAr();

    expect(en.settingsSystemPrompt, isNotEmpty);
    expect(ar.settingsSystemPrompt, isNotEmpty);
    expect(ar.settingsSystemPrompt, isNot(en.settingsSystemPrompt));
    expect(
      en.settingsSystemPromptHelp(4000),
      contains('4000'),
      reason: 'the help text carries the field cap',
    );
    expect(ar.settingsSystemPromptHelp(4000), contains('4000'));
    expect(ar.settingsSystemPromptSave, isNot(en.settingsSystemPromptSave));
    expect(ar.settingsSystemPromptClear, isNot(en.settingsSystemPromptClear));
    expect(ar.settingsSystemPromptSaved, isNot(en.settingsSystemPromptSaved));
    expect(
      ar.settingsSystemPromptCleared,
      isNot(en.settingsSystemPromptCleared),
    );
  });

  test('the output token budget strings are localized in both locales', () {
    final AppLocalizationsEn en = AppLocalizationsEn();
    final AppLocalizationsAr ar = AppLocalizationsAr();

    expect(en.settingsMaxTokens, isNotEmpty);
    expect(ar.settingsMaxTokens, isNotEmpty);
    expect(ar.settingsMaxTokens, isNot(en.settingsMaxTokens));
    expect(ar.settingsMaxTokensHelp, isNot(en.settingsMaxTokensHelp));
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

    final gateway = FakeAiGateway(
      models: FakeAiService.widgetModels,
      error: const AiErrorException(
        AiError(AiErrorKind.server, message: 'the model exploded'),
      ),
    );
    final container = await buildChatContainer(gateway: gateway);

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

  group('stored language validation', () {
    test('an unsupported stored language code falls back to system', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        LocaleNotifier.storageKey: 'fr',
      });
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: <Override>[
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
      );
      addTearDown(container.dispose);

      expect(container.read(localeProvider), isNull);
    });

    test(
      'select returns false and reverts when the write is refused',
      () async {
        final (ProviderContainer container, _) =
            await _failingLocaleContainer();

        final bool saved = await container
            .read(localeProvider.notifier)
            .select(const Locale('ar'));

        expect(saved, isFalse);
        expect(container.read(localeProvider), isNull);
      },
    );

    test(
      'select restores the previous locale when the write is refused',
      () async {
        final (ProviderContainer container, _FailingPreferencesStore store) =
            await _failingLocaleContainer();
        store.failWrites = false;
        final notifier = container.read(localeProvider.notifier);
        expect(await notifier.select(const Locale('ar')), isTrue);
        expect(container.read(localeProvider), const Locale('ar'));

        store.failWrites = true;
        final bool saved = await notifier.select(const Locale('en'));

        expect(saved, isFalse);
        expect(container.read(localeProvider), const Locale('ar'));
      },
    );

    test(
      'select restores the previous locale when removal is refused',
      () async {
        final (ProviderContainer container, _FailingPreferencesStore store) =
            await _failingLocaleContainer();
        store.failWrites = false;
        final notifier = container.read(localeProvider.notifier);
        expect(await notifier.select(const Locale('ar')), isTrue);

        store.failWrites = true;
        final bool saved = await notifier.select(null);

        expect(saved, isFalse);
        expect(container.read(localeProvider), const Locale('ar'));
      },
    );

    test('a failed older select does not revert a newer selection', () async {
      final (ProviderContainer container, _FailingPreferencesStore store) =
          await _failingLocaleContainer();
      store.failWrites = false;
      final notifier = container.read(localeProvider.notifier);
      store.delayGate = Completer<void>();
      store.delayedValue = 'ar';

      final Future<bool> older = notifier.select(const Locale('ar'));
      await pumpEventQueue();
      final Future<bool> newer = notifier.select(const Locale('en'));
      expect(container.read(localeProvider), const Locale('en'));

      store.delayGate!.complete();
      expect(await older, isFalse);
      expect(await newer, isTrue);
      expect(
        container.read(localeProvider),
        const Locale('en'),
        reason: 'a failed older write must not clobber the newer selection',
      );
      expect(
        (await SharedPreferences.getInstance()).getString(
          LocaleNotifier.storageKey,
        ),
        'en',
      );
    });

    test('a newer failed select settles on the older successful one', () async {
      final (ProviderContainer container, _FailingPreferencesStore store) =
          await _failingLocaleContainer();
      store.failWrites = false;
      final notifier = container.read(localeProvider.notifier);
      store.delayGate = Completer<void>();
      store.delayedValue = 'ar';
      store.delayedResult = true;

      final Future<bool> older = notifier.select(const Locale('ar'));
      await pumpEventQueue();
      // The newer selection fails while the older write is still in flight.
      store.failWrites = true;
      final Future<bool> newer = notifier.select(null);
      store.delayGate!.complete();

      expect(await older, isTrue);
      expect(await newer, isFalse);
      expect(
        container.read(localeProvider),
        const Locale('ar'),
        reason: 'state must match the value the disk actually holds',
      );
      expect(
        store.durable(LocaleNotifier.storageKey),
        'ar',
        reason: 'the durable store must hold the value state settled on',
      );
    });

    test('select returns true when the write is persisted', () async {
      final (ProviderContainer container, _FailingPreferencesStore store) =
          await _failingLocaleContainer();
      store.failWrites = false;

      final bool saved = await container
          .read(localeProvider.notifier)
          .select(const Locale('en'));

      expect(saved, isTrue);
      expect(container.read(localeProvider), const Locale('en'));
    });
  });
}

Future<(ProviderContainer, _FailingPreferencesStore)>
_failingLocaleContainer() async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final store = _FailingPreferencesStore();
  SharedPreferencesStorePlatform.instance = store;
  addTearDown(() => SharedPreferences.setMockInitialValues(<String, Object>{}));
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: <Override>[sharedPreferencesProvider.overrideWithValue(prefs)],
  );
  addTearDown(container.dispose);
  return (container, store);
}

class _FailingPreferencesStore extends SharedPreferencesStorePlatform {
  bool failWrites = true;
  final Map<String, Object> _data = <String, Object>{};

  /// A write for this value waits for [delayGate] and then fails, so a test
  /// can let a newer write land first.
  Object? delayedValue;
  Completer<void>? delayGate;

  /// Whether the delayed write succeeds once [delayGate] opens.
  bool delayedResult = false;

  /// The durable value for [key], accounting for the plugin's prefix.
  Object? durable(String key) => _data['flutter.$key'];

  @override
  Future<bool> clear() async => true;

  @override
  Future<Map<String, Object>> getAll() async => Map<String, Object>.of(_data);

  @override
  Future<bool> remove(String key) async {
    if (failWrites) return false;
    _data.remove(key);
    return true;
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (value == delayedValue) {
      await delayGate!.future;
      if (!delayedResult) return false;
      _data[key] = value;
      return true;
    }
    if (failWrites) return false;
    _data[key] = value;
    return true;
  }
}

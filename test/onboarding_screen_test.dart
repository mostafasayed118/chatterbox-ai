import 'package:chat_ai_app/app/routes.dart';
import 'package:chat_ai_app/core/storage/storage_providers.dart';
import 'package:chat_ai_app/features/auth/onboarding_provider.dart';
import 'package:chat_ai_app/features/auth/screens/onboarding_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'helpers/l10n.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';

void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    prefs = await SharedPreferences.getInstance();
  });

  Future<void> pumpOnboarding(
    WidgetTester tester, {
    SharedPreferences? preferences,
    Locale? locale,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          sharedPreferencesProvider.overrideWithValue(preferences ?? prefs),
        ],
        child: MaterialApp(
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          initialRoute: AppRoutes.onboarding,
          routes: <String, WidgetBuilder>{
            AppRoutes.onboarding: (_) => const OnboardingScreen(),
            AppRoutes.chat: (_) => const Scaffold(body: Text('chat screen')),
            AppRoutes.settings:
                (_) => const Scaffold(body: Text('settings screen')),
          },
        ),
      ),
    );
  }

  group('OnboardingScreen', () {
    testWidgets('shows the title, the subtitle and the continue button', (
      tester,
    ) async {
      await pumpOnboarding(tester);

      expect(find.text(enL10n.onboardingTitle), findsOneWidget);
      expect(find.text(enL10n.onboardingSubtitle), findsOneWidget);
      expect(find.text(enL10n.continueButton), findsOneWidget);
    });

    testWidgets('continuing stores the flag and opens the chat screen', (
      tester,
    ) async {
      await pumpOnboarding(tester);
      expect(prefs.getBool(OnboardingStatusNotifier.storageKey), isNull);

      // Consent is required before the app will send anything to a provider.
      await tester.tap(find.byType(Checkbox));
      await tester.pump();

      await tester.tap(find.text(enL10n.continueButton));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();

      expect(prefs.getBool(OnboardingStatusNotifier.storageKey), isTrue);
      expect(find.text('chat screen'), findsOneWidget);
      expect(
        tester.state<NavigatorState>(find.byType(Navigator)).canPop(),
        isFalse,
        reason: 'chat replaces onboarding, so Back cannot return to it',
      );
    });

    testWidgets('continue is blocked until the privacy notice is accepted', (
      tester,
    ) async {
      await pumpOnboarding(tester);

      final button = tester.widget<ElevatedButton>(
        find.widgetWithText(ElevatedButton, enL10n.continueButton),
      );
      expect(button.onPressed, isNull, reason: 'disabled while unchecked');

      await tester.tap(find.text(enL10n.continueButton));
      await tester.pump();
      expect(prefs.getBool(OnboardingStatusNotifier.storageKey), isNull);
      expect(find.text('chat screen'), findsNothing);

      await tester.tap(find.byType(Checkbox));
      await tester.pump();

      final enabled = tester.widget<ElevatedButton>(
        find.widgetWithText(ElevatedButton, enL10n.continueButton),
      );
      expect(enabled.onPressed, isNotNull);
    });

    testWidgets('the privacy policy opens from the onboarding card', (
      tester,
    ) async {
      await pumpOnboarding(tester);

      await tester.tap(find.text(enL10n.privacyPolicyLink));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.textContaining(enL10n.privacyConsentBody), findsOneWidget);
      expect(find.textContaining(enL10n.privacyPolicyLocation), findsOneWidget);
    });

    testWidgets(
      'a refused completion keeps the user here and reports the failure',
      (tester) async {
        final (SharedPreferences failingPrefs, _FailingPreferencesStore store) =
            await _failingPreferences();
        await pumpOnboarding(tester, preferences: failingPrefs);

        await tester.tap(find.byType(Checkbox));
        await tester.pump();
        await tester.tap(find.text(enL10n.continueButton));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.text('chat screen'), findsNothing);
        expect(find.text(enL10n.persistenceFailed), findsOneWidget);
        expect(store.persisted, isEmpty);
      },
    );

    testWidgets('the continue arrow mirrors in Arabic', (tester) async {
      await pumpOnboarding(tester, locale: const Locale('ar'));

      final Finder arrow = find.byIcon(Icons.arrow_forward);
      expect(arrow, findsOneWidget);

      final Finder mirror = find.descendant(
        of: arrow,
        matching: find.byType(Transform),
      );
      expect(mirror, findsOneWidget, reason: 'RTL draws the arrow mirrored');
      expect(tester.widget<Transform>(mirror).transform.storage[0], -1.0);
    });

    testWidgets('the continue arrow is not mirrored in English', (
      tester,
    ) async {
      await pumpOnboarding(tester, locale: const Locale('en'));

      final Finder arrow = find.byIcon(Icons.arrow_forward);
      expect(arrow, findsOneWidget);
      expect(
        find.descendant(of: arrow, matching: find.byType(Transform)),
        findsNothing,
      );
    });
  });

  group('OnboardingStatusNotifier', () {
    test(
      'complete returns false and stays incomplete when the write is refused',
      () async {
        final (SharedPreferences failingPrefs, _) = await _failingPreferences();
        final container = ProviderContainer(
          overrides: <Override>[
            sharedPreferencesProvider.overrideWithValue(failingPrefs),
          ],
        );
        addTearDown(container.dispose);

        final bool completed =
            await container
                .read(onboardingCompletedProvider.notifier)
                .complete();

        expect(completed, isFalse);
        expect(container.read(onboardingCompletedProvider), isFalse);
      },
    );

    test(
      'complete returns false instead of throwing when the write throws',
      () async {
        final (SharedPreferences failingPrefs, _) = await _failingPreferences(
          throwOnWrite: true,
        );
        final container = ProviderContainer(
          overrides: <Override>[
            sharedPreferencesProvider.overrideWithValue(failingPrefs),
          ],
        );
        addTearDown(container.dispose);

        final bool completed =
            await container
                .read(onboardingCompletedProvider.notifier)
                .complete();

        expect(completed, isFalse);
        expect(container.read(onboardingCompletedProvider), isFalse);
      },
    );

    test('complete returns true and marks the state complete', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final healthyPrefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: <Override>[
          sharedPreferencesProvider.overrideWithValue(healthyPrefs),
        ],
      );
      addTearDown(container.dispose);

      final bool completed =
          await container.read(onboardingCompletedProvider.notifier).complete();

      expect(completed, isTrue);
      expect(container.read(onboardingCompletedProvider), isTrue);
      expect(healthyPrefs.getBool(OnboardingStatusNotifier.storageKey), isTrue);
    });
  });
}

Future<(SharedPreferences, _FailingPreferencesStore)> _failingPreferences({
  bool throwOnWrite = false,
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final store = _FailingPreferencesStore(throwOnWrite: throwOnWrite);
  SharedPreferencesStorePlatform.instance = store;
  addTearDown(() => SharedPreferences.setMockInitialValues(<String, Object>{}));
  return (await SharedPreferences.getInstance(), store);
}

class _FailingPreferencesStore extends SharedPreferencesStorePlatform {
  _FailingPreferencesStore({this.throwOnWrite = false});

  final bool throwOnWrite;
  final Map<String, Object> _data = <String, Object>{};

  Map<String, Object> get persisted => Map<String, Object>.unmodifiable(_data);

  @override
  Future<bool> clear() async => true;

  @override
  Future<Map<String, Object>> getAll() async => Map<String, Object>.of(_data);

  @override
  Future<bool> remove(String key) async {
    if (throwOnWrite) throw StateError('remove failed');
    return false;
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (throwOnWrite) throw StateError('set failed');
    return false;
  }
}

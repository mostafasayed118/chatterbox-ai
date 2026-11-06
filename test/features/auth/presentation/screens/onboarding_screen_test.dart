import 'package:chat_ai_app/core/routing/links.dart';
import 'package:chat_ai_app/core/routing/routes.dart';
import 'package:chat_ai_app/core/domain/ports/key_store.dart';
import 'package:chat_ai_app/core/data/keys/key_preferences.dart';
import 'package:chat_ai_app/core/data/keys/memory_key_store.dart';
import 'package:chat_ai_app/core/presentation/layout/app_layout.dart';
import 'package:chat_ai_app/core/presentation/providers/key_store_providers.dart';
import 'package:chat_ai_app/core/presentation/providers/storage_providers.dart';
import 'package:chat_ai_app/core/presentation/theme/app_theme.dart';
import 'package:chat_ai_app/features/auth/presentation/providers/onboarding_provider.dart';
import 'package:chat_ai_app/features/auth/presentation/screens/onboarding_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import '../../../../helpers/l10n.dart';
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
    KeyStore? keyStore,
    Size size = const Size(1000, 2000),
    double textScale = 1,
  }) async {
    // Tall enough by default that the consent card and the key step are both
    // laid out on screen, so taps hit the buttons instead of the scroll
    // viewport. Callers pass a real phone size to exercise clipping.
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          sharedPreferencesProvider.overrideWithValue(preferences ?? prefs),
          keyPreferencesProvider.overrideWithValue(
            KeyPreferences(preferences ?? prefs),
          ),
          keyStoreProvider.overrideWithValue(keyStore ?? MemoryKeyStore()),
        ],
        child: MaterialApp(
          locale: locale,
          // The real theme: the CTA size, the muted subtitle and the type
          // scale under test all come from it.
          theme: lightModeTheme,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder:
              (BuildContext context, Widget? child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(textScale)),
                child: child ?? const SizedBox.shrink(),
              ),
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

  Future<void> openKeyStep(WidgetTester tester) async {
    await tester.ensureVisible(find.byType(Checkbox));
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    await tester.ensureVisible(find.text(enL10n.continueButton));
    await tester.tap(find.text(enL10n.continueButton));
    await tester.pump();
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

    testWidgets('caps the form at 480dp and centers it on a tablet', (
      tester,
    ) async {
      await pumpOnboarding(tester, size: const Size(1024, 1400));

      final Rect cta = tester.getRect(
        find.widgetWithText(ElevatedButton, enL10n.continueButton),
      );
      expect(cta.width, AppContentWidth.form);
      expect(cta.left, (1024 - AppContentWidth.form) / 2);
    });

    testWidgets('the later path stores the flag and opens the chat screen', (
      tester,
    ) async {
      final MemoryKeyStore store = MemoryKeyStore();
      await pumpOnboarding(tester, keyStore: store);
      expect(prefs.getBool(OnboardingStatusNotifier.storageKey), isNull);

      // Consent is required before the app will send anything to a provider.
      await openKeyStep(tester);
      expect(find.text(enL10n.onboardingKeyTitle), findsOneWidget);

      await tester.tap(find.text(enL10n.onboardingLater));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();

      expect(prefs.getBool(OnboardingStatusNotifier.storageKey), isTrue);
      expect(store.value, isNull, reason: 'Later must not save a key');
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
      expect(find.text(enL10n.onboardingKeyTitle), findsNothing);

      await tester.tap(find.byType(Checkbox));
      await tester.pump();

      final enabled = tester.widget<ElevatedButton>(
        find.widgetWithText(ElevatedButton, enL10n.continueButton),
      );
      expect(enabled.onPressed, isNotNull);
    });

    testWidgets('the continue button spans the page and holds its label', (
      tester,
    ) async {
      await pumpOnboarding(tester, size: const Size(360, 640));

      expect(tester.takeException(), isNull, reason: 'nothing may overflow');

      final Rect button = tester.getRect(
        find.widgetWithText(ElevatedButton, enL10n.continueButton),
      );
      final Rect label = tester.getRect(find.text(enL10n.continueButton));
      final Rect arrow = tester.getRect(find.byIcon(Icons.arrow_forward));

      expect(
        button.width,
        closeTo(360 - 32, 0.5),
        reason: 'the CTA fills the page padding instead of a fixed 290',
      );
      expect(button.height, greaterThanOrEqualTo(52));
      expect(label.left, greaterThanOrEqualTo(button.left));
      expect(label.right, lessThanOrEqualTo(button.right));
      expect(arrow.right, lessThanOrEqualTo(button.right));
    });

    testWidgets('a 2.0 text scale does not clip the continue button', (
      tester,
    ) async {
      await pumpOnboarding(tester, size: const Size(360, 640), textScale: 2);

      expect(
        tester.takeException(),
        isNull,
        reason: 'a fixed-height row clipped the label before',
      );

      final Rect button = tester.getRect(
        find.widgetWithText(ElevatedButton, enL10n.continueButton),
      );
      final Rect label = tester.getRect(find.text(enL10n.continueButton));
      expect(label.left, greaterThanOrEqualTo(button.left));
      expect(label.right, lessThanOrEqualTo(button.right));
      expect(button.height, greaterThanOrEqualTo(52));
    });

    testWidgets('the key field has no floating label', (tester) async {
      await pumpOnboarding(tester);
      await openKeyStep(tester);

      final TextField field = tester.widget<TextField>(find.byType(TextField));
      expect(
        field.decoration!.labelText,
        isNull,
        reason: 'the card title names the field, so a label would repeat it',
      );
      expect(field.decoration!.hintText, 'rv_...');
      expect(
        find.text(enL10n.settingsApiKey),
        findsNothing,
        reason: 'the duplicate "River AI ..." label is gone',
      );
    });

    testWidgets('the key field is named for screen readers', (tester) async {
      await pumpOnboarding(tester);
      await openKeyStep(tester);

      final SemanticsHandle semantics = tester.ensureSemantics();
      try {
        await tester.enterText(find.byType(TextField), 'rv_secret');
        await tester.pump();

        // The editable node itself, not a label box stacked above it.
        final SemanticsNode field = tester.getSemantics(find.byType(TextField));
        expect(
          field.label,
          contains(enL10n.settingsApiKey),
          reason: 'the card title must reach the semantics tree too',
        );
        expect(
          field.label,
          isNot('rv_...'),
          reason: 'on its own the hint does not name the field',
        );
        // A dead label box stacked above the field carries no value; this one
        // is the node the user types into.
        expect(
          field.value,
          isNotEmpty,
          reason: 'the named node is the editable field',
        );
      } finally {
        semantics.dispose();
      }
    });

    testWidgets('the key CTA grows instead of clipping at 2.0 scale', (
      tester,
    ) async {
      await pumpOnboarding(tester, size: const Size(360, 640), textScale: 2);
      await openKeyStep(tester);

      expect(
        tester.takeException(),
        isNull,
        reason: 'a fixed-height CTA would clip the label here',
      );
      final Rect button = tester.getRect(
        find.widgetWithText(ElevatedButton, enL10n.onboardingKeyAction),
      );
      final Rect label = tester.getRect(find.text(enL10n.onboardingKeyAction));
      expect(label.left, greaterThanOrEqualTo(button.left));
      expect(label.right, lessThanOrEqualTo(button.right));
      expect(label.top, greaterThanOrEqualTo(button.top));
      expect(label.bottom, lessThanOrEqualTo(button.bottom));
      expect(button.height, greaterThanOrEqualTo(52));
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
      expect(
        find.widgetWithText(SelectableText, kPrivacyPolicyUrl),
        findsOneWidget,
        reason: 'the dialog must show the hosted policy address',
      );
    });

    testWidgets(
      'a refused completion keeps the user here and reports the failure',
      (tester) async {
        final (SharedPreferences failingPrefs, _FailingPreferencesStore store) =
            await _failingPreferences();
        await pumpOnboarding(tester, preferences: failingPrefs);

        await openKeyStep(tester);
        await tester.tap(find.text(enL10n.onboardingLater));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.text('chat screen'), findsNothing);
        expect(find.text(enL10n.persistenceFailed), findsOneWidget);
        expect(store.persisted, isEmpty);
      },
    );

    testWidgets('the key step rejects an empty value inline', (tester) async {
      final MemoryKeyStore store = MemoryKeyStore();
      await pumpOnboarding(tester, keyStore: store);
      await openKeyStep(tester);

      await tester.tap(find.text(enL10n.onboardingKeyAction));
      await tester.pump();

      expect(find.text(enL10n.onboardingKeyRequired), findsOneWidget);
      expect(store.value, isNull);
      expect(prefs.getBool(OnboardingStatusNotifier.storageKey), isNull);
      expect(find.text('chat screen'), findsNothing);
    });

    testWidgets('a session-only key store shows the session-only note', (
      tester,
    ) async {
      await pumpOnboarding(tester, keyStore: _SessionOnlyKeyStore());
      await openKeyStep(tester);

      expect(find.text(enL10n.settingsSavedForSession), findsOneWidget);
    });

    testWidgets('a persistent key store shows no session-only note', (
      tester,
    ) async {
      await pumpOnboarding(tester, keyStore: MemoryKeyStore());
      await openKeyStep(tester);

      expect(find.text(enL10n.settingsSavedForSession), findsNothing);
    });

    testWidgets('the key step rejects a value without the rv_ prefix', (
      tester,
    ) async {
      final MemoryKeyStore store = MemoryKeyStore();
      await pumpOnboarding(tester, keyStore: store);
      await openKeyStep(tester);

      await tester.enterText(find.byType(TextField), 'not-a-river-key');
      await tester.tap(find.text(enL10n.onboardingKeyAction));
      await tester.pump();

      expect(find.text(enL10n.onboardingKeyInvalid), findsOneWidget);
      expect(store.value, isNull);
      expect(prefs.getBool(OnboardingStatusNotifier.storageKey), isNull);
      expect(find.text('chat screen'), findsNothing);
    });

    testWidgets('a valid key is stored and opens the chat screen', (
      tester,
    ) async {
      final MemoryKeyStore store = MemoryKeyStore();
      await pumpOnboarding(tester, keyStore: store);
      await openKeyStep(tester);

      final TextField field = tester.widget<TextField>(find.byType(TextField));
      expect(field.obscureText, isTrue);
      expect(field.decoration!.hintText, 'rv_...');

      await tester.enterText(find.byType(TextField), '  rv_secret  ');
      await tester.tap(find.text(enL10n.onboardingKeyAction));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();

      expect(store.value, 'rv_secret', reason: 'the value is trimmed');
      expect(prefs.getBool(OnboardingStatusNotifier.storageKey), isTrue);
      expect(find.text('chat screen'), findsOneWidget);
    });

    testWidgets('a refused key write keeps the user on the key step', (
      tester,
    ) async {
      await pumpOnboarding(tester, keyStore: _RefusingKeyStore());
      await openKeyStep(tester);

      await tester.enterText(find.byType(TextField), 'rv_secret');
      await tester.tap(find.text(enL10n.onboardingKeyAction));
      await tester.pump();

      expect(find.text(enL10n.settingsKeyStorageFailed), findsOneWidget);
      expect(prefs.getBool(OnboardingStatusNotifier.storageKey), isNull);
      expect(find.text('chat screen'), findsNothing);

      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
    });

    testWidgets('revoking consent blocks the stale save and later actions', (
      tester,
    ) async {
      final MemoryKeyStore store = MemoryKeyStore();
      await pumpOnboarding(tester, keyStore: store);
      await openKeyStep(tester);
      await tester.enterText(find.byType(TextField), 'rv_secret');

      // Revoke consent after the key step opened. The frame has not rebuilt
      // yet, so the stale Save button is still tappable: exactly the race the
      // handler guard must refuse.
      await tester.tap(find.byType(Checkbox));
      await tester.tap(find.text(enL10n.onboardingKeyAction));
      await tester.pump();

      expect(store.value, isNull);
      expect(prefs.getBool(OnboardingStatusNotifier.storageKey), isNull);
      expect(find.text('chat screen'), findsNothing);
      expect(find.text(enL10n.onboardingKeyTitle), findsNothing);

      // Accept again, reopen the key step, revoke, and try the stale Later.
      await tester.tap(find.byType(Checkbox));
      await tester.pump();
      await tester.tap(find.text(enL10n.continueButton));
      await tester.pump();
      expect(find.text(enL10n.onboardingKeyTitle), findsOneWidget);

      await tester.tap(find.byType(Checkbox));
      await tester.tap(find.text(enL10n.onboardingLater));
      await tester.pump();

      expect(store.value, isNull);
      expect(prefs.getBool(OnboardingStatusNotifier.storageKey), isNull);
      expect(find.text('chat screen'), findsNothing);

      // Continue is disabled again, so it cannot reopen the step either.
      await tester.tap(find.text(enL10n.continueButton));
      await tester.pump();
      expect(find.text(enL10n.onboardingKeyTitle), findsNothing);
      expect(prefs.getBool(OnboardingStatusNotifier.storageKey), isNull);
    });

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

/// A key store that refuses writes, so the value never reaches read-back.
class _RefusingKeyStore extends MemoryKeyStore {
  @override
  Future<bool> write(String value) async => false;
}

/// A store whose values live only for this process (the web build).
class _SessionOnlyKeyStore extends MemoryKeyStore {
  @override
  bool get isSessionOnly => true;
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

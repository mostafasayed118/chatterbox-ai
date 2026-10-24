import 'package:chat_ai_app/app/routes.dart';
import 'package:chat_ai_app/core/storage/storage_providers.dart';
import 'package:chat_ai_app/features/auth/onboarding_provider.dart';
import 'package:chat_ai_app/features/auth/screens/onboarding_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'helpers/l10n.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';

void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    prefs = await SharedPreferences.getInstance();
  });

  Future<void> pumpOnboarding(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
        child: MaterialApp(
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
  });
}

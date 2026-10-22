import 'package:chat_ai_app/core/ai/ai_providers.dart';
import 'package:chat_ai_app/features/auth/screens/onboarding_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'helpers/l10n.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';

const String _onboardingCompletedKey = 'onboarding.completed';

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
          initialRoute: '/onboarding',
          routes: <String, WidgetBuilder>{
            '/onboarding': (_) => const OnboardingScreen(),
            '/chat': (_) => const Scaffold(body: Text('chat screen')),
            '/settings': (_) => const Scaffold(body: Text('settings screen')),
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
      expect(prefs.getBool(_onboardingCompletedKey), isNull);

      // Consent is required before the app will send anything to a provider.
      await tester.tap(find.byType(Checkbox));
      await tester.pump();

      await tester.tap(find.text(enL10n.continueButton));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();

      expect(prefs.getBool(_onboardingCompletedKey), isTrue);
      expect(find.text('chat screen'), findsOneWidget);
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
      expect(prefs.getBool(_onboardingCompletedKey), isNull);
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
    });
  });
}

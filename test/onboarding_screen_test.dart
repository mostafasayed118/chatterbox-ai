import 'package:chat_ai_app/core/ai/ai_providers.dart';
import 'package:chat_ai_app/core/utils/app_strings.dart';
import 'package:chat_ai_app/features/auth/screens/onboarding_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

      expect(find.text(AppStrings.onboardingTitle), findsOneWidget);
      expect(find.text(AppStrings.onboardingSubTitle), findsOneWidget);
      expect(find.text(AppStrings.continueButton), findsOneWidget);
    });

    testWidgets('continuing stores the flag and opens the chat screen', (
      tester,
    ) async {
      await pumpOnboarding(tester);
      expect(prefs.getBool(_onboardingCompletedKey), isNull);

      await tester.tap(find.text(AppStrings.continueButton));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();

      expect(prefs.getBool(_onboardingCompletedKey), isTrue);
      expect(find.text('chat screen'), findsOneWidget);
    });
  });
}

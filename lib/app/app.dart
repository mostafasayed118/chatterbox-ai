import 'package:chat_ai_app/core/theme/app_theme.dart';
import 'package:chat_ai_app/core/theme/theme_notifier.dart';
import 'package:chat_ai_app/core/utils/app_strings.dart';
import 'package:chat_ai_app/features/auth/onboarding_provider.dart';
import 'package:chat_ai_app/features/auth/screens/onboarding_screen.dart';
import 'package:chat_ai_app/features/chat_gemini/screens/home_screen.dart';
import 'package:chat_ai_app/features/settings/screens/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class MyApp extends ConsumerWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeProvider);
    final onboarded = ref.watch(onboardingCompletedProvider);
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: AppStrings.appName,
      theme: lightModeTheme,
      darkTheme: darkModeTheme,
      themeMode: themeMode,
      initialRoute: onboarded ? '/chat' : '/onboarding',
      routes: <String, WidgetBuilder>{
        '/onboarding': (_) => const OnboardingScreen(),
        '/chat': (_) => const HomeScreen(),
        '/settings': (_) => const SettingsScreen(),
      },
    );
  }
}

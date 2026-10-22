import 'package:chat_ai_app/core/theme/app_theme.dart';
import 'package:chat_ai_app/core/theme/theme_notifier.dart';
import 'package:chat_ai_app/features/auth/onboarding_provider.dart';
import 'package:chat_ai_app/features/auth/screens/onboarding_screen.dart';
import 'package:chat_ai_app/features/chat_gemini/screens/conversations_screen.dart';
import 'package:chat_ai_app/features/chat_gemini/screens/home_screen.dart';
import 'package:chat_ai_app/features/settings/locale_provider.dart';
import 'package:chat_ai_app/features/settings/screens/settings_screen.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class MyApp extends ConsumerWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeProvider);
    final onboarded = ref.watch(onboardingCompletedProvider);
    final locale = ref.watch(localeProvider);
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      // NOTE: this build runs ABOVE the MaterialApp, so AppLocalizations is not
      // in scope here - `onGenerateTitle` is the hook that runs below the
      // delegates with a context that can resolve them.
      onGenerateTitle:
          (titleContext) => AppLocalizations.of(titleContext).appName,
      theme: lightModeTheme,
      darkTheme: darkModeTheme,
      themeMode: themeMode,
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      initialRoute: onboarded ? '/chat' : '/onboarding',
      routes: <String, WidgetBuilder>{
        '/onboarding': (_) => const OnboardingScreen(),
        '/chat': (_) => const HomeScreen(),
        '/conversations': (_) => const ConversationsScreen(),
        '/settings': (_) => const SettingsScreen(),
      },
    );
  }
}

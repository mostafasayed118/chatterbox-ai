import 'package:chat_ai_app/app/listeners/persistence_failure_listener.dart';
import 'package:chat_ai_app/app/listeners/reminder_reconciler.dart';
import 'package:chat_ai_app/core/routing/routes.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/ai_providers.dart';
import 'package:chat_ai_app/core/presentation/theme/app_theme.dart';
import 'package:chat_ai_app/core/presentation/theme/theme_notifier.dart';
import 'package:chat_ai_app/features/auth/presentation/providers/onboarding_provider.dart';
import 'package:chat_ai_app/features/auth/presentation/screens/onboarding_screen.dart';
import 'package:chat_ai_app/features/chat/presentation/screens/conversations_screen.dart';
import 'package:chat_ai_app/features/chat/presentation/screens/home_screen.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/chat_data_tile.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/chat_migration_tile.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/web_search_notice_listener.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/web_search_settings_tile.dart';
import 'package:chat_ai_app/features/notifications/presentation/widgets/reminder_settings_tile.dart';
import 'package:chat_ai_app/features/recovery/presentation/screens/recovery_code_gate.dart';
import 'package:chat_ai_app/features/recovery/presentation/widgets/recovery_code_tile.dart';
import 'package:chat_ai_app/features/settings/presentation/providers/locale_provider.dart';
import 'package:chat_ai_app/features/settings/presentation/screens/settings_screen.dart';
import 'package:chat_ai_app/features/settings/presentation/widgets/advanced_settings_tile.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class MyApp extends ConsumerStatefulWidget {
  const MyApp({super.key});

  @override
  ConsumerState<MyApp> createState() => _MyAppState();
}

class _MyAppState extends ConsumerState<MyApp> {
  final GlobalKey<ScaffoldMessengerState> _scaffoldMessengerKey =
      GlobalKey<ScaffoldMessengerState>();

  @override
  void initState() {
    super.initState();
    // Start model discovery once, before the first frame. The app bar widgets
    // watch this provider while building; a cold watch there would dispatch
    // GET /models from inside build.
    ref.read(aiModelsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeProvider);
    final onboarded = ref.watch(onboardingCompletedProvider);
    final locale = ref.watch(localeProvider);
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: _scaffoldMessengerKey,
      // Below Localizations, above the Navigator: the recovery gate can use
      // the generated strings, and failures are reported even when settings or
      // a popup route is current.
      builder: (context, child) {
        final bool isDark = Theme.of(context).brightness == Brightness.dark;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness:
                isDark ? Brightness.light : Brightness.dark,
            statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
            systemNavigationBarColor: Colors.transparent,
            systemNavigationBarIconBrightness:
                isDark ? Brightness.light : Brightness.dark,
          ),
          child: RecoveryCodeGate(
            child: PersistenceFailureListener(
              messengerKey: _scaffoldMessengerKey,
              child: ReminderReconciler(
                child: WebSearchNoticeListener(
                  messengerKey: _scaffoldMessengerKey,
                  child: child ?? const SizedBox.shrink(),
                ),
              ),
            ),
          ),
        );
      },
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
      initialRoute: onboarded ? AppRoutes.chat : AppRoutes.onboarding,
      routes: <String, WidgetBuilder>{
        AppRoutes.onboarding: (_) => const OnboardingScreen(),
        AppRoutes.chat: (_) => const HomeScreen(),
        AppRoutes.conversations: (_) => const ConversationsScreen(),
        AppRoutes.settings:
            (_) => const SettingsScreen(
              headerTiles: <Widget>[ChatMigrationTile()],
              extraTiles: <Widget>[
                ReminderSettingsTile(),
                WebSearchSettingsTile(),
                AdvancedSettingsTile(),
                RecoveryCodeTile(),
                ChatDataTile(),
              ],
            ),
      },
    );
  }
}

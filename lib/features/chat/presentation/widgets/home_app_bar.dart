import 'package:chat_ai_app/core/routing/routes.dart';
import 'package:chat_ai_app/core/presentation/theme/app_theme.dart';
import 'package:chat_ai_app/core/presentation/theme/theme_notifier.dart';
import 'package:chat_ai_app/core/utils/app_assets.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/model_picker.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/status_chip.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Title, navigation, theme toggle and the model/status row.
class HomeAppBar extends ConsumerWidget implements PreferredSizeWidget {
  const HomeAppBar({super.key});

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight + 46);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final themeMode = ref.watch(themeProvider);
    final isDark = switch (themeMode) {
      ThemeMode.dark => true,
      ThemeMode.light => false,
      ThemeMode.system =>
        MediaQuery.platformBrightnessOf(context) == Brightness.dark,
    };

    return AppBar(
      automaticallyImplyLeading: false,
      title: Row(
        children: <Widget>[
          Image.asset(AppAssets.icon, height: 32),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              l10n.homeTitle,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyLarge!.copyWith(
                fontSize: FontSize.large,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          ),
        ],
      ),
      actions: <Widget>[
        IconButton(
          tooltip: l10n.conversationsTitle,
          onPressed:
              () => Navigator.of(context).pushNamed(AppRoutes.conversations),
          icon: const Icon(Icons.history),
        ),
        Semantics(
          label: l10n.toggleDarkMode,
          child: IconButton(
            tooltip: l10n.toggleDarkMode,
            // The icon shows the resolved brightness, so the tap must flip
            // that brightness. A plain mode toggle would no-op from system+dark.
            onPressed:
                () => ref
                    .read(themeProvider.notifier)
                    .setTheme(isDark ? ThemeMode.light : ThemeMode.dark),
            icon: Icon(
              isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
            ),
          ),
        ),
        IconButton(
          tooltip: l10n.settingsTitle,
          onPressed: () => Navigator.of(context).pushNamed(AppRoutes.settings),
          icon: const Icon(Icons.settings_outlined),
        ),
      ],
      bottom: const PreferredSize(
        preferredSize: Size.fromHeight(46),
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Row(
            children: <Widget>[
              Icon(Icons.smart_toy_outlined, size: 16),
              SizedBox(width: 6),
              ModelPicker(),
              Spacer(),
              StatusChip(),
            ],
          ),
        ),
      ),
    );
  }
}

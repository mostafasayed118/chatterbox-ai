import 'package:chat_ai_app/core/utils/app_assets.dart';
import 'package:chat_ai_app/core/utils/app_colors.dart';
import 'package:chat_ai_app/features/auth/onboarding_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';

class OnboardingScreen extends ConsumerWidget {
  const OnboardingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: <Widget>[
            Column(
              children: <Widget>[
                Text(
                  l10n.onboardingTitle,
                  style: Theme.of(context).textTheme.bodyLarge!.copyWith(
                    color: AppColors.primaryColor,
                    fontSize: 23,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  l10n.onboardingSubtitle,
                  style: Theme.of(context).textTheme.bodySmall!.copyWith(
                    color:
                        Theme.of(context).brightness == Brightness.dark
                            ? AppColors.whiteColor
                            : AppColors.greyLightColor,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
            Image.asset(AppAssets.onboarding, height: 280),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: () async {
                await ref.read(onboardingCompletedProvider.notifier).complete();
                if (!context.mounted) return;
                await Navigator.of(context).pushNamed('/chat');
              },
              style: Theme.of(context).elevatedButtonTheme.style,
              child: SizedBox(
                height: 50,
                width: 290,
                child: Row(
                  children: <Widget>[
                    const Spacer(),
                    Text(
                      l10n.continueButton,
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                    const Spacer(),
                    const Icon(
                      Icons.arrow_forward,
                      color: AppColors.whiteColor,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

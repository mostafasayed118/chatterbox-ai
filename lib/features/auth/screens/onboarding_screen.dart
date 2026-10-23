import 'package:chat_ai_app/core/utils/app_assets.dart';
import 'package:chat_ai_app/core/utils/app_colors.dart';
import 'package:chat_ai_app/features/auth/onboarding_provider.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  /// The user must read and accept the privacy notice before chatting: the app
  /// sends their messages to a third-party AI provider.
  bool _accepted = false;

  Future<void> _showPolicy() {
    final l10n = AppLocalizations.of(context);
    return showDialog<void>(
      context: context,
      builder:
          (dialogContext) => AlertDialog(
            title: Text(l10n.privacyPolicyLink),
            content: SingleChildScrollView(
              child: Text(
                '${l10n.privacyConsentBody}\n\n'
                'The full policy ships with the app source as PRIVACY.md.',
              ),
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(l10n.done),
              ),
            ],
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              const SizedBox(height: 24),
              Text(
                l10n.onboardingTitle,
                textAlign: TextAlign.center,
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
              const SizedBox(height: 16),
              Image.asset(AppAssets.onboarding, height: 220),
              const SizedBox(height: 16),
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      // The whole row toggles the box. The policy link used to
                      // live inside the tile, so tapping the middle of the row
                      // opened the dialog instead of ticking the box.
                      InkWell(
                        onTap: () => setState(() => _accepted = !_accepted),
                        child: Row(
                          children: <Widget>[
                            Checkbox(
                              value: _accepted,
                              onChanged:
                                  (value) => setState(
                                    () => _accepted = value ?? false,
                                  ),
                            ),
                            Expanded(
                              child: Text(
                                l10n.privacyAccept,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: TextButton(
                          onPressed: _showPolicy,
                          child: Text(l10n.privacyPolicyLink),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                // Disabled until the privacy notice is accepted.
                onPressed:
                    _accepted
                        ? () async {
                          await ref
                              .read(onboardingCompletedProvider.notifier)
                              .complete();
                          if (!context.mounted) return;
                          await Navigator.of(context).pushNamed('/chat');
                        }
                        : null,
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
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:chat_ai_app/app/routes.dart';
import 'package:chat_ai_app/core/theme/app_theme.dart';
import 'package:chat_ai_app/core/utils/app_assets.dart';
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
                '${l10n.privacyPolicyLocation}',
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

  Future<void> _continue() async {
    final bool completed =
        await ref.read(onboardingCompletedProvider.notifier).complete();
    if (!mounted) return;
    if (!completed) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).persistenceFailed)),
      );
      return;
    }
    await Navigator.of(
      context,
    ).pushNamedAndRemoveUntil(AppRoutes.chat, (_) => false);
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
                  color: Theme.of(context).colorScheme.primary,
                  fontSize: FontSize.extraLarge,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                l10n.onboardingSubtitle,
                style: Theme.of(context).textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              Image.asset(AppAssets.onboarding, height: 220),
              const SizedBox(height: 16),
              _ConsentCard(
                accepted: _accepted,
                onChanged: (value) => setState(() => _accepted = value),
                onShowPolicy: _showPolicy,
              ),
              const SizedBox(height: 16),
              _ContinueButton(onPressed: _accepted ? _continue : null),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}

class _ConsentCard extends StatelessWidget {
  const _ConsentCard({
    required this.accepted,
    required this.onChanged,
    required this.onShowPolicy,
  });

  final bool accepted;
  final ValueChanged<bool> onChanged;
  final VoidCallback onShowPolicy;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            // The whole row toggles the box. The policy link used to live
            // inside the tile, so tapping the middle of the row opened the
            // dialog instead of ticking the box.
            InkWell(
              onTap: () => onChanged(!accepted),
              child: Row(
                children: <Widget>[
                  Checkbox(
                    value: accepted,
                    onChanged: (value) => onChanged(value ?? false),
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
                onPressed: onShowPolicy,
                child: Text(l10n.privacyPolicyLink),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ContinueButton extends StatelessWidget {
  const _ContinueButton({required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ElevatedButton(
      // Disabled until the privacy notice is accepted.
      onPressed: onPressed,
      style: Theme.of(context).elevatedButtonTheme.style,
      child: SizedBox(
        height: 50,
        width: 290,
        child: Row(
          children: <Widget>[
            const Spacer(),
            Text(l10n.continueButton),
            const Spacer(),
            const Icon(Icons.arrow_forward),
          ],
        ),
      ),
    );
  }
}

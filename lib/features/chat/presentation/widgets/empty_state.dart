import 'package:chat_ai_app/core/utils/app_assets.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';

/// First-run prompt chips, shown until the thread has a message.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.onPromptSelected});

  final ValueChanged<String> onPromptSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final prompts = <String>[
      l10n.emptyPromptOne,
      l10n.emptyPromptTwo,
      l10n.emptyPromptThree,
    ];
    return SingleChildScrollView(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Image.asset(AppAssets.onboarding, height: 140),
              const SizedBox(height: 12),
              Text(
                l10n.emptyTitle,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
              const SizedBox(height: 6),
              Text(
                l10n.emptySubtitle,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: <Widget>[
                  for (final prompt in prompts)
                    ActionChip(
                      label: Text(prompt),
                      onPressed: () => onPromptSelected(prompt),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

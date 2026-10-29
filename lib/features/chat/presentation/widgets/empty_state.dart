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
    final theme = Theme.of(context);
    // The audit's narrowest capture: at 320-333dp the prompt chips wrap to one
    // per run, and a 120px illustration plus 20px padding pushes the last one
    // below a 640px viewport. Shrink the art and the frame there, not on the
    // widths that already fit.
    final bool narrow = MediaQuery.sizeOf(context).width <= 333;
    final prompts = <String>[
      l10n.emptyPromptOne,
      l10n.emptyPromptTwo,
      l10n.emptyPromptThree,
    ];
    return SingleChildScrollView(
      padding: EdgeInsets.all(narrow ? 16 : 20),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Image.asset(AppAssets.onboarding, height: narrow ? 88 : 120),
            const SizedBox(height: 8),
            Text(
              l10n.emptyTitle,
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall,
            ),
            const SizedBox(height: 4),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Text(
                l10n.emptySubtitle,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium!.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 8,
              // The 48px tap-target halo already separates the pills, so the
              // extra run gap stays small enough for three prompts to fit at
              // 360x640 without a scroll.
              runSpacing: 2,
              alignment: WrapAlignment.center,
              children: <Widget>[
                for (final prompt in prompts)
                  ActionChip(
                    // Material lays a chip label out on one line and clips the
                    // overflow, so a label wider than the chip was cut mid-word
                    // with no ellipsis. The chip is the last word on the width:
                    // it ellipsises rather than clips.
                    label: Text(
                      prompt,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onPressed: () => onPromptSelected(prompt),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

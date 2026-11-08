import 'package:chat_ai_app/core/ai/domain/advanced_settings.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/advanced_settings_provider.dart';
import 'package:chat_ai_app/core/presentation/theme/app_theme.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/usage_meter.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A one-line meter for the last request's provider-reported token usage.
///
/// Hidden until a request actually reports numbers: an empty bar would imply a
/// measurement the app does not have.
class UsageMeterBar extends ConsumerWidget {
  const UsageMeterBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final UsageSnapshot? usage = ref.watch(usageMeterProvider);
    if (usage == null) return const SizedBox.shrink();
    final AdvancedSettings settings =
        ref.watch(advancedSettingsProvider).value ?? AdvancedSettings.defaults;
    final String summary = usageSummary(
      promptTokens: usage.promptTokens,
      completionTokens: usage.completionTokens,
      budgetTokens: settings.contextBudgetTokens,
    );
    if (summary.isEmpty) return const SizedBox.shrink();

    final l10n = AppLocalizations.of(context);
    final Color muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Semantics(
      label: l10n.usageDetailsTitle,
      child: Tooltip(
        message: l10n.usageDetailsTitle,
        child: InkWell(
          onTap:
              () => showDialog<void>(
                context: context,
                builder:
                    (BuildContext _) => _UsageDialog(
                      usage: usage,
                      budget: settings.contextBudgetTokens,
                    ),
              ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 2),
            child: Row(
              children: <Widget>[
                Icon(Icons.data_usage, size: 12, color: muted),
                const SizedBox(width: 4),
                Expanded(
                  child: Row(
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          l10n.usageContext,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: FontSize.micro,
                            color: muted,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      // The numbers and separators are one LTR run even when
                      // the label is RTL; without this the bidi algorithm
                      // reverses the segments ("64 / 22 · 100.0K").
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          summary,
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: FontSize.micro,
                            color: muted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _UsageDialog extends StatelessWidget {
  const _UsageDialog({required this.usage, required this.budget});

  final UsageSnapshot usage;
  final int budget;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final int? prompt = usage.promptTokens;
    final int? completion = usage.completionTokens;
    return AlertDialog(
      title: Text(l10n.usageDetailsTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _row(
            l10n.usageDetailsPrompt,
            prompt == null ? '—' : formatTokenCount(prompt),
          ),
          _row(
            l10n.usageDetailsCompletion,
            completion == null ? '—' : formatTokenCount(completion),
          ),
          _row(l10n.usageDetailsBudget, formatTokenCount(budget)),
          const SizedBox(height: 8),
          Text(
            prompt == null && completion == null
                ? l10n.usageUnavailable
                : l10n.usageReported,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.done),
        ),
      ],
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(children: <Widget>[Expanded(child: Text(label)), Text(value)]),
    );
  }
}

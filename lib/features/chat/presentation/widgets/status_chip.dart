import 'package:chat_ai_app/core/ai/presentation/providers/ai_providers.dart';
import 'package:chat_ai_app/core/presentation/theme/app_theme.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Connection indicator beside the model picker.
///
/// Requires a bounded width. The label is one line with an ellipsis, so it can
/// only shrink below its intrinsic width when the parent caps it; the app bar
/// does that with `kModelPickerMaxWidth`. Unbounded, a long localized label
/// ("Unavailable" / "غير متاح") overflows the 46dp model row at large text
/// scales instead of ellipsising.
class StatusChip extends ConsumerWidget {
  const StatusChip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    // An empty 200 list means the provider serves no model: offline.
    final models = ref.watch(aiModelsProvider);
    final connected = models.hasValue && models.value!.isNotEmpty;
    // Both app themes register ChatPalette.
    final palette = Theme.of(context).extension<ChatPalette>()!;
    final statusColor = connected ? palette.online : palette.offline;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        CircleAvatar(radius: 5, backgroundColor: statusColor),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            connected ? l10n.online : l10n.offline,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(
              context,
            ).textTheme.labelMedium!.copyWith(color: statusColor),
          ),
        ),
      ],
    );
  }
}

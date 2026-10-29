import 'package:chat_ai_app/core/ai/presentation/providers/ai_providers.dart';
import 'package:chat_ai_app/core/presentation/theme/app_theme.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Connection indicator beside the model picker.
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

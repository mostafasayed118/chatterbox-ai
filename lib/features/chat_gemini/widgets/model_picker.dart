import 'package:chat_ai_app/core/ai/ai_model.dart';
import 'package:chat_ai_app/core/ai/ai_providers.dart';
import 'package:chat_ai_app/core/ai/ai_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';

/// App-bar control that lets the user pick which model answers the chat.
class ModelPicker extends ConsumerWidget {
  const ModelPicker({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final models = ref.watch(aiModelsProvider);
    final selectedId = ref.watch(selectedModelProvider);

    return models.when(
      loading:
          () => const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
      error: (error, _) {
        final missingKey =
            error is AiException && error.type == AiErrorType.notConfigured;
        if (missingKey) {
          return Tooltip(
            message: '${l10n.apiKeyMissingTitle}. ${l10n.apiKeyMissingBody}',
            child: IconButton(
              tooltip: l10n.openSettings,
              onPressed: () {
                try {
                  Navigator.of(context).pushNamed('/settings');
                } catch (_) {
                  // No route registered (bare widget test).
                }
              },
              icon: const Icon(Icons.key_off_outlined, size: 20),
            ),
          );
        }
        return Tooltip(
          message: l10n.modelUnavailable,
          child: IconButton(
            tooltip: l10n.retry,
            onPressed: () => ref.invalidate(aiModelsProvider),
            icon: const Icon(Icons.cloud_off_outlined, size: 20),
          ),
        );
      },
      data: (list) {
        if (list.isEmpty) {
          return Tooltip(
            message: l10n.modelUnavailable,
            child: const Icon(Icons.cloud_off_outlined, size: 20),
          );
        }

        final ids = list.map((model) => model.id).toSet();
        final fallback =
            ids.contains(AiModel.defaultId) ? AiModel.defaultId : list.first.id;
        final value = ids.contains(selectedId) ? selectedId : fallback;

        if (value != selectedId) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!context.mounted) return;
            ref.read(selectedModelProvider.notifier).select(value);
          });
        }

        return DropdownButtonHideUnderline(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 150),
            child: DropdownButton<String>(
              value: value,
              isDense: true,
              // isExpanded gives the item Text a bounded width so the
              // ellipsis can actually apply; without it the longest model
              // name overflows the app bar.
              isExpanded: true,
              icon: const Icon(Icons.expand_more, size: 18),
              style: Theme.of(context).textTheme.bodySmall,
              items: <DropdownMenuItem<String>>[
                for (final model in list)
                  DropdownMenuItem<String>(
                    value: model.id,
                    child: Text(
                      model.label,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
              ],
              onChanged: (id) {
                if (id != null) {
                  ref.read(selectedModelProvider.notifier).select(id);
                }
              },
            ),
          ),
        );
      },
    );
  }
}

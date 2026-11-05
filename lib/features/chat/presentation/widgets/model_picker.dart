import 'package:chat_ai_app/core/routing/routes.dart';
import 'package:chat_ai_app/core/ai/domain/ai_error.dart';
import 'package:chat_ai_app/core/ai/domain/ai_model.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/ai_providers.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/effective_model_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';

/// Width budget the app bar gives the model control and the status chip.
///
/// One number for both halves of the row: the row still fits a 320dp screen at
/// `textScaler` 2.0, and the two controls stay visually balanced.
const double kModelPickerMaxWidth = 150;

/// App-bar control that lets the user pick which model answers the chat.
class ModelPicker extends ConsumerWidget {
  const ModelPicker({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final models = ref.watch(aiModelsProvider);
    // The same fallback the request uses: a stale saved id cannot make the
    // label disagree with the model actually sent.
    final selectedId = ref.watch(effectiveModelProvider);

    return models.when(
      loading: () => const _ModelPickerLoading(),
      error: (error, _) => _ModelPickerError(error: error),
      data:
          (list) =>
              list.isEmpty
                  ? _ModelUnavailable(
                    message: l10n.modelUnavailable,
                    tooltip: l10n.retry,
                    onPressed: () => ref.invalidate(aiModelsProvider),
                  )
                  : _ModelDropdown(
                    models: list,
                    value: _displayedModel(list, selectedId),
                  ),
    );
  }

  /// A saved id the provider no longer serves falls back for display only:
  /// persisting it from build would mutate prefs during layout.
  static String _displayedModel(List<AiModel> models, String selectedId) {
    final ids = models.map((AiModel model) => model.id).toSet();
    if (ids.contains(selectedId)) return selectedId;
    if (ids.contains(AiModel.defaultId)) return AiModel.defaultId;
    return models.first.id;
  }
}

class _ModelPickerLoading extends StatelessWidget {
  const _ModelPickerLoading();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 18,
      height: 18,
      child: CircularProgressIndicator(strokeWidth: 2),
    );
  }
}

class _ModelPickerError extends ConsumerWidget {
  const _ModelPickerError({required this.error});

  final Object error;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final Object failure = error;
    final missingKey =
        failure is AiErrorException &&
        failure.error.kind == AiErrorKind.notConfigured;
    if (missingKey) {
      return Tooltip(
        message: '${l10n.apiKeyMissingTitle}. ${l10n.apiKeyMissingBody}',
        child: IconButton(
          tooltip: l10n.openSettings,
          onPressed: () => Navigator.of(context).pushNamed(AppRoutes.settings),
          icon: const Icon(Icons.key_off_outlined, size: 20),
        ),
      );
    }
    return _ModelUnavailable(
      message: l10n.modelUnavailable,
      tooltip: l10n.retry,
      onPressed: () => ref.invalidate(aiModelsProvider),
    );
  }
}

class _ModelUnavailable extends StatelessWidget {
  const _ModelUnavailable({
    required this.message,
    required this.tooltip,
    required this.onPressed,
  });

  final String message;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: message,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: const Icon(Icons.cloud_off_outlined, size: 20),
      ),
    );
  }
}

class _ModelDropdown extends ConsumerWidget {
  const _ModelDropdown({required this.models, required this.value});

  final List<AiModel> models;
  final String value;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DropdownButtonHideUnderline(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: kModelPickerMaxWidth),
        child: DropdownButton<String>(
          value: value,
          isDense: true,
          // isExpanded gives the item Text a bounded width so the ellipsis can
          // actually apply; without it the longest model name overflows the
          // app bar.
          isExpanded: true,
          icon: const Icon(Icons.expand_more, size: 18),
          style: Theme.of(context).textTheme.bodySmall,
          items: <DropdownMenuItem<String>>[
            for (final model in models)
              DropdownMenuItem<String>(
                value: model.id,
                child: _ModelItem(model: model),
              ),
          ],
          onChanged: (id) async {
            if (id == null) return;
            final bool saved = await ref
                .read(selectedModelProvider.notifier)
                .select(id);
            if (!saved && context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(AppLocalizations.of(context).persistenceFailed),
                ),
              );
            }
          },
        ),
      ),
    );
  }
}

class _ModelItem extends StatelessWidget {
  const _ModelItem({required this.model});

  final AiModel model;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Row(
      spacing: 4,
      children: <Widget>[
        Expanded(
          child: Text(
            model.label,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        if (model.supportsVision)
          Tooltip(
            message: l10n.modelCapabilityVision,
            child: const Icon(Icons.visibility_outlined, size: 14),
          ),
        if (model.supportsReasoning)
          Tooltip(
            message: l10n.modelCapabilityReasoning,
            child: const Icon(Icons.psychology_outlined, size: 14),
          ),
      ],
    );
  }
}

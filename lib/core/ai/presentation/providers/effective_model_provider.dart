import 'package:chat_ai_app/core/ai/domain/ai_model.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/ai_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The model the next request actually uses, and the one the picker shows.
///
/// A saved id the provider no longer serves used to be displayed as the
/// fallback while [send] still submitted the stale id. Both sides now read this
/// provider, so the label and the request can never disagree.
///
/// Discovery states deliberately keep the saved id: while the list is loading
/// or failed there is no verified replacement, and silently switching to
/// `AiModel.defaultId` would change what the user asked for without evidence
/// that the saved model is gone. Once the list arrives, a stale id is replaced.
final effectiveModelProvider = Provider<String>((ref) {
  final String selected = ref.watch(selectedModelProvider);
  return ref
      .watch(aiModelsProvider)
      .maybeWhen(
        data: (models) {
          if (models.isEmpty) return selected;
          final ids = <String>{for (final model in models) model.id};
          if (ids.contains(selected)) return selected;
          if (ids.contains(AiModel.defaultId)) return AiModel.defaultId;
          return models.first.id;
        },
        // Loading or failed model discovery: keep the user's saved choice.
        orElse: () => selected,
      );
});

import 'ai_model.dart';

/// Merges provider-listed models with the local capability catalog and picks
/// automatic fallbacks.
abstract final class ModelCatalog {
  /// Preserves the provider's id and display name while filling capability
  /// flags from the known metadata.
  static AiModel merge(AiModel raw) {
    final known = AiModel.fromId(raw.id);
    if (!known.capabilitiesKnown) return raw;
    return AiModel(
      id: raw.id,
      displayName: raw.displayName ?? known.displayName,
      supportsReasoning: raw.supportsReasoning || known.supportsReasoning,
      supportsVision: raw.supportsVision || known.supportsVision,
      contextWindowTokens: raw.contextWindowTokens ?? known.contextWindowTokens,
      capabilitiesKnown: true,
    );
  }

  /// The preferred vision model when it can see, otherwise the first vision
  /// model, otherwise null.
  static AiModel? pickVisionFallback(
    List<AiModel> models, {
    String? preferredId,
  }) {
    if (preferredId != null) {
      for (final model in models) {
        if (model.id == preferredId && model.supportsVision) return model;
      }
    }
    for (final model in models) {
      if (model.supportsVision) return model;
    }
    return null;
  }

  /// The preferred model when present, otherwise the first model.
  static AiModel? pickFirst(List<AiModel> models, {String? preferredId}) {
    if (preferredId != null) {
      for (final model in models) {
        if (model.id == preferredId) return model;
      }
    }
    return models.isEmpty ? null : models.first;
  }
}

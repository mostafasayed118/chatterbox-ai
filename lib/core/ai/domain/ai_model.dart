/// Immutable description of a model exposed by an AI provider.
///
/// River is OpenAI-compatible and publishes models under `vendor/Model-Name`
/// ids. [AiModel.fromId] attaches known display names and capability flags
/// while still accepting ids that River adds later, so a newly published
/// model shows up in the picker without a code change.
class AiModel {
  const AiModel({
    required this.id,
    this.displayName,
    this.supportsReasoning = false,
    this.supportsVision = false,
    this.contextWindowTokens,
    this.capabilitiesKnown = false,
  });

  /// Provider-scoped model id, e.g. `deepseek-ai/DeepSeek-V4.1-Flash`.
  final String id;

  /// Model used until the user picks another one.
  static const String defaultId = 'deepseek-ai/DeepSeek-V4.1-Flash';

  /// Human friendly name shown in the model picker.
  final String? displayName;

  /// Whether the model emits a separate `reasoning_content` stream.
  final bool supportsReasoning;

  /// Whether the model accepts image parts in the request content.
  final bool supportsVision;

  /// Provider context window when it is known, in tokens.
  final int? contextWindowTokens;

  /// Whether [supportsReasoning] and [supportsVision] came from the catalog
  /// rather than from the conservative "unknown is text-only" default.
  final bool capabilitiesKnown;

  /// Label used in the UI. Falls back to the raw id for unknown models.
  String get label => displayName ?? id;

  /// Builds a model from a provider id, applying known metadata.
  factory AiModel.fromId(String id) => _metadata[id] ?? AiModel(id: id);

  static const Map<String, AiModel> _metadata = <String, AiModel>{
    'deepseek-ai/DeepSeek-V4.1-Flash': AiModel(
      id: 'deepseek-ai/DeepSeek-V4.1-Flash',
      displayName: 'DeepSeek V4.1 Flash',
      supportsReasoning: true,
      capabilitiesKnown: true,
    ),
    'deepseek-ai/DeepSeek-V4.1-Flash-1017': AiModel(
      id: 'deepseek-ai/DeepSeek-V4.1-Flash-1017',
      displayName: 'DeepSeek V4.1 Flash (1017)',
      supportsReasoning: true,
      capabilitiesKnown: true,
    ),
    'zai-org/GLM-5.3-Flash': AiModel(
      id: 'zai-org/GLM-5.3-Flash',
      displayName: 'GLM 5.3 Flash',
      supportsReasoning: true,
      capabilitiesKnown: true,
    ),
    'nvidia/NVIDIA-Nemotron-3.5-Super-VL-120B-A12B-NVFP4': AiModel(
      id: 'nvidia/NVIDIA-Nemotron-3.5-Super-VL-120B-A12B-NVFP4',
      displayName: 'Nemotron 3.5 Super VL',
      supportsReasoning: false,
      supportsVision: true,
      capabilitiesKnown: true,
    ),
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is AiModel && other.id == id);

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => 'AiModel($id)';
}

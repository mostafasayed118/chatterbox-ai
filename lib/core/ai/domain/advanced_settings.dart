import 'context_budget.dart';

/// User-facing controls for the rewritten AI core.
final class AdvancedSettings {
  const AdvancedSettings({
    this.contextPolicy = ContextPolicy.auto,
    this.contextBudgetTokens = 100000,
    this.maxTokens = 4096,
    this.temperature,
    this.topP,
    this.seed,
    this.stop = const <String>[],
    this.requestTimeoutSeconds = 300,
    this.retryAttempts = 3,
    this.maxInputChars = 1000000,
    this.systemPromptMaxChars = 200000,
    this.showTrimNotice = true,
  });

  static const AdvancedSettings defaults = AdvancedSettings();
  static const Object _unset = Object();

  final ContextPolicy contextPolicy;
  final int contextBudgetTokens;
  final int maxTokens;
  final double? temperature;
  final double? topP;
  final int? seed;
  final List<String> stop;
  final int requestTimeoutSeconds;
  final int retryAttempts;
  final int maxInputChars;
  final int systemPromptMaxChars;
  final bool showTrimNotice;

  AdvancedSettings copyWith({
    ContextPolicy? contextPolicy,
    int? contextBudgetTokens,
    int? maxTokens,
    Object? temperature = _unset,
    Object? topP = _unset,
    Object? seed = _unset,
    List<String>? stop,
    int? requestTimeoutSeconds,
    int? retryAttempts,
    int? maxInputChars,
    int? systemPromptMaxChars,
    bool? showTrimNotice,
  }) {
    return AdvancedSettings(
      contextPolicy: contextPolicy ?? this.contextPolicy,
      contextBudgetTokens: contextBudgetTokens ?? this.contextBudgetTokens,
      maxTokens: maxTokens ?? this.maxTokens,
      temperature:
          identical(temperature, _unset)
              ? this.temperature
              : temperature as double?,
      topP: identical(topP, _unset) ? this.topP : topP as double?,
      seed: identical(seed, _unset) ? this.seed : seed as int?,
      stop: stop ?? this.stop,
      requestTimeoutSeconds:
          requestTimeoutSeconds ?? this.requestTimeoutSeconds,
      retryAttempts: retryAttempts ?? this.retryAttempts,
      maxInputChars: maxInputChars ?? this.maxInputChars,
      systemPromptMaxChars: systemPromptMaxChars ?? this.systemPromptMaxChars,
      showTrimNotice: showTrimNotice ?? this.showTrimNotice,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'contextPolicy': contextPolicy.name,
    'contextBudgetTokens': contextBudgetTokens,
    'maxTokens': maxTokens,
    'temperature': temperature,
    'topP': topP,
    'seed': seed,
    'stop': stop,
    'requestTimeoutSeconds': requestTimeoutSeconds,
    'retryAttempts': retryAttempts,
    'maxInputChars': maxInputChars,
    'systemPromptMaxChars': systemPromptMaxChars,
    'showTrimNotice': showTrimNotice,
  };

  factory AdvancedSettings.fromJson(Map<String, Object?> json) {
    final rawPolicy = json['contextPolicy'];
    final policy = ContextPolicy.values.firstWhere(
      (ContextPolicy value) => value.name == rawPolicy,
      orElse: () => ContextPolicy.auto,
    );
    final rawTemperature = json['temperature'];
    final rawTopP = json['topP'];
    final rawSeed = json['seed'];
    final rawStop = json['stop'];

    return AdvancedSettings(
      contextPolicy: policy,
      contextBudgetTokens:
          _int(json['contextBudgetTokens']) ?? defaults.contextBudgetTokens,
      maxTokens: _int(json['maxTokens']) ?? defaults.maxTokens,
      temperature: rawTemperature is num ? rawTemperature.toDouble() : null,
      topP: rawTopP is num ? rawTopP.toDouble() : null,
      seed: rawSeed is int ? rawSeed : null,
      stop:
          rawStop is List
              ? <String>[
                for (final Object? entry in rawStop)
                  if (entry is String) entry,
              ]
              : const <String>[],
      requestTimeoutSeconds:
          _int(json['requestTimeoutSeconds']) ?? defaults.requestTimeoutSeconds,
      retryAttempts: _int(json['retryAttempts']) ?? defaults.retryAttempts,
      maxInputChars: _int(json['maxInputChars']) ?? defaults.maxInputChars,
      systemPromptMaxChars:
          _int(json['systemPromptMaxChars']) ?? defaults.systemPromptMaxChars,
      showTrimNotice:
          json['showTrimNotice'] is bool
              ? json['showTrimNotice']! as bool
              : defaults.showTrimNotice,
    );
  }

  /// Clamps every value into the range the UI promises.
  AdvancedSettings validated() {
    final cleanedStop = <String>[
      for (final String entry in stop)
        if (entry.trim().isNotEmpty) entry.trim(),
    ];
    return AdvancedSettings(
      contextPolicy: contextPolicy,
      contextBudgetTokens: contextBudgetTokens.clamp(4000, 1000000),
      maxTokens: maxTokens.clamp(1, 131072),
      temperature: temperature?.clamp(0.0, 2.0),
      topP: topP?.clamp(0.0, 1.0),
      seed: seed,
      stop: cleanedStop.take(4).toList(growable: false),
      requestTimeoutSeconds:
          requestTimeoutSeconds == 0
              ? 0
              : requestTimeoutSeconds.clamp(30, 1800),
      retryAttempts: retryAttempts.clamp(0, 5),
      maxInputChars: maxInputChars.clamp(8000, 2000000),
      systemPromptMaxChars: systemPromptMaxChars.clamp(4000, 500000),
      showTrimNotice: showTrimNotice,
    );
  }

  static int? _int(Object? value) => value is int ? value : null;
}

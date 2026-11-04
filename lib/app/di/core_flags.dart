import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Compile-time switches for the core rewrite.
///
/// Every flag defaults to `false`, so a build without `--dart-define` runs the
/// pre-rewrite path unchanged.
class CoreFlags {
  const CoreFlags({
    this.useNewAiCore = false,
    this.useNewStorage = false,
    this.useNewInputs = false,
    this.useAdvancedSettings = false,
  });

  factory CoreFlags.fromEnvironment() => const CoreFlags(
    useNewAiCore: bool.fromEnvironment('USE_NEW_AI_CORE', defaultValue: true),
    useNewStorage: bool.fromEnvironment('USE_NEW_STORAGE', defaultValue: true),
    useNewInputs: bool.fromEnvironment('USE_NEW_INPUTS'),
    useAdvancedSettings: bool.fromEnvironment('USE_ADVANCED_SETTINGS'),
  );

  final bool useNewAiCore;
  final bool useNewStorage;
  final bool useNewInputs;
  final bool useAdvancedSettings;
}

final Provider<CoreFlags> coreFlagsProvider = Provider<CoreFlags>(
  (Ref ref) => CoreFlags.fromEnvironment(),
);

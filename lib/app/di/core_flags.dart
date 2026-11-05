import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Compile-time switches for the core rewrite.
///
/// The constructor defaults every flag to `false` for tests that want the
/// prefs path; [CoreFlags.fromEnvironment] defaults the shipped build to the
/// new storage path. [useNewInputs] and [useAdvancedSettings] are reserved and
/// currently have no consumers.
class CoreFlags {
  const CoreFlags({
    this.useNewStorage = false,
    this.useNewInputs = false,
    this.useAdvancedSettings = false,
  });

  factory CoreFlags.fromEnvironment() => const CoreFlags(
    useNewStorage: bool.fromEnvironment('USE_NEW_STORAGE', defaultValue: true),
    useNewInputs: bool.fromEnvironment('USE_NEW_INPUTS'),
    useAdvancedSettings: bool.fromEnvironment('USE_ADVANCED_SETTINGS'),
  );

  final bool useNewStorage;
  final bool useNewInputs;
  final bool useAdvancedSettings;
}

final Provider<CoreFlags> coreFlagsProvider = Provider<CoreFlags>(
  (Ref ref) => CoreFlags.fromEnvironment(),
);

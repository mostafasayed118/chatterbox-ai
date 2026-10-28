import 'package:chat_ai_app/core/presentation/providers/storage_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether the user has already been through onboarding.
///
/// Persisted so the welcome screen is shown once, not on every launch.
class OnboardingStatusNotifier extends Notifier<bool> {
  /// Preferences key marking onboarding as completed.
  static const String storageKey = 'onboarding.completed';

  @override
  bool build() =>
      ref.read(sharedPreferencesProvider).getBool(storageKey) ?? false;

  /// Marks onboarding complete, returning whether the flag was persisted.
  Future<bool> complete() async {
    bool saved;
    try {
      saved = await ref
          .read(sharedPreferencesProvider)
          .setBool(storageKey, true);
    } on Object {
      saved = false;
    }
    if (saved) state = true;
    return saved;
  }
}

final onboardingCompletedProvider =
    NotifierProvider<OnboardingStatusNotifier, bool>(
      OnboardingStatusNotifier.new,
    );

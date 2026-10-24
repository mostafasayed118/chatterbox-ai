import 'package:chat_ai_app/core/storage/storage_providers.dart';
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

  Future<void> complete() async {
    state = true;
    await ref.read(sharedPreferencesProvider).setBool(storageKey, true);
  }
}

final onboardingCompletedProvider =
    NotifierProvider<OnboardingStatusNotifier, bool>(
      OnboardingStatusNotifier.new,
    );

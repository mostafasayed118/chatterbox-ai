import 'package:chat_ai_app/core/ai/ai_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const String _onboardingCompletedKey = 'onboarding.completed';

/// Whether the user has already been through onboarding.
///
/// Persisted so the welcome screen is shown once, not on every launch.
class OnboardingStatusNotifier extends Notifier<bool> {
  @override
  bool build() =>
      ref.read(sharedPreferencesProvider).getBool(_onboardingCompletedKey) ??
      false;

  Future<void> complete() async {
    state = true;
    await ref
        .read(sharedPreferencesProvider)
        .setBool(_onboardingCompletedKey, true);
  }
}

final onboardingCompletedProvider =
    NotifierProvider<OnboardingStatusNotifier, bool>(
      OnboardingStatusNotifier.new,
    );

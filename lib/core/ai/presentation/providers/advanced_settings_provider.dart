import 'package:chat_ai_app/core/ai/domain/advanced_settings.dart';
import 'package:chat_ai_app/core/storage/presentation/providers/settings_repository_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Loads and persists the user-facing AI controls.
class AdvancedSettingsNotifier extends AsyncNotifier<AdvancedSettings> {
  static const String storageKey = 'advanced_settings';

  @override
  Future<AdvancedSettings> build() async {
    try {
      final values = await ref.read(settingsRepositoryProvider).loadAll();
      final raw = values[storageKey];
      if (raw is Map) {
        return AdvancedSettings.fromJson(
          Map<String, Object?>.from(raw),
        ).validated();
      }
    } on Object {
      // A corrupt or unavailable settings store must not block the app.
    }
    return AdvancedSettings.defaults;
  }

  /// Persists [value] after clamping it; false when the write failed.
  Future<bool> save(AdvancedSettings value) async {
    final normalized = value.validated();
    try {
      await ref
          .read(settingsRepositoryProvider)
          .put(storageKey, normalized.toJson());
      state = AsyncData<AdvancedSettings>(normalized);
      return true;
    } on Object {
      return false;
    }
  }

  Future<bool> reset() => save(AdvancedSettings.defaults);
}

final AsyncNotifierProvider<AdvancedSettingsNotifier, AdvancedSettings>
advancedSettingsProvider =
    AsyncNotifierProvider<AdvancedSettingsNotifier, AdvancedSettings>(
      AdvancedSettingsNotifier.new,
    );

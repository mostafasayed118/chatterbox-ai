import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../storage/conversation_store.dart';
import '../storage/key_store.dart';
import 'ai_model.dart';
import 'ai_service.dart';
import 'api_config.dart';
import 'river_ai_service.dart';

/// Overridden in `main()` with the instance created before the app starts.
///
/// Keeping it synchronous means every consumer can read preferences without
/// an async gap, and tests can inject an in-memory implementation.
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) =>
      throw UnimplementedError(
        'sharedPreferencesProvider must be overridden in ProviderScope',
      ),
);

/// Persists the chat threads. Built from [sharedPreferencesProvider].
final conversationStoreProvider = Provider<ConversationStore>(
  (ref) => ConversationStore(ref.watch(sharedPreferencesProvider)),
);

/// The API key read from secure storage during startup.
///
/// The platform keychain is async, so `main()` reads it once and hands the
/// value in; this keeps [apiKeyProvider] synchronous for every consumer.
final initialApiKeyProvider = Provider<String>((ref) => '');

const String _baseUrlKey = 'ai.base_url';
const String _selectedModelKey = 'ai.selected_model';

/// The API key the user saved, falling back to the build-time key.
class ApiKeyNotifier extends Notifier<String> {
  @override
  String build() {
    final initial = ref.read(initialApiKeyProvider).trim();
    if (initial.isNotEmpty) return initial;
    return ApiConfig.environmentApiKey;
  }

  Future<void> save(String key) async {
    final trimmed = key.trim();
    state = trimmed;
    await ref.read(keyStoreProvider).write(trimmed);
  }

  Future<void> clear() async {
    await ref.read(keyStoreProvider).delete();
    state = ApiConfig.environmentApiKey;
  }
}

final apiKeyProvider = NotifierProvider<ApiKeyNotifier, String>(
  ApiKeyNotifier.new,
);

/// The backend base URL the user saved, falling back to the build-time URL.
class BaseUrlNotifier extends Notifier<String> {
  @override
  String build() {
    final stored = ref.read(sharedPreferencesProvider).getString(_baseUrlKey);
    if (stored != null && stored.trim().isNotEmpty) return stored;
    return ApiConfig.environmentBaseUrl;
  }

  Future<void> save(String url) async {
    var normalised = url.trim();
    while (normalised.endsWith('/')) {
      normalised = normalised.substring(0, normalised.length - 1);
    }
    state = normalised;
    await ref
        .read(sharedPreferencesProvider)
        .setString(_baseUrlKey, normalised);
  }

  /// Resets to the build-time default.
  Future<void> clear() async {
    await ref.read(sharedPreferencesProvider).remove(_baseUrlKey);
    state = ApiConfig.environmentBaseUrl;
  }
}

final baseUrlProvider = NotifierProvider<BaseUrlNotifier, String>(
  BaseUrlNotifier.new,
);

/// Resolved configuration handed to the AI service.
final apiConfigProvider = Provider<ApiConfig>(
  (ref) => ApiConfig(
    baseUrl: ref.watch(baseUrlProvider),
    apiKey: ref.watch(apiKeyProvider),
  ),
);

/// The single AI backend used by the app.
final aiServiceProvider = Provider<AiService>((ref) {
  final service = RiverAiService(config: ref.watch(apiConfigProvider));
  ref.onDispose(service.dispose);
  return service;
});

/// Models the current credentials can access.
///
/// Refetches whenever the key or base URL changes.
final aiModelsProvider = FutureProvider<List<AiModel>>((ref) async {
  final service = ref.watch(aiServiceProvider);
  return service.listModels();
});

/// The model the user picked, persisted across launches.
class SelectedModelNotifier extends Notifier<String> {
  @override
  String build() {
    final stored = ref
        .read(sharedPreferencesProvider)
        .getString(_selectedModelKey);
    if (stored != null && stored.trim().isNotEmpty) return stored;
    return AiModel.defaultId;
  }

  Future<void> select(String id) async {
    state = id;
    await ref.read(sharedPreferencesProvider).setString(_selectedModelKey, id);
  }
}

final selectedModelProvider = NotifierProvider<SelectedModelNotifier, String>(
  SelectedModelNotifier.new,
);

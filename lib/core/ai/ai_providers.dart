import 'dart:async';

import 'package:chat_ai_app/core/ai/ai_model.dart';
import 'package:chat_ai_app/core/ai/ai_service.dart';
import 'package:chat_ai_app/core/ai/api_config.dart';
import 'package:chat_ai_app/core/ai/base_url.dart';
import 'package:chat_ai_app/core/ai/river_ai_service.dart';
import 'package:chat_ai_app/core/storage/key_store.dart';
import 'package:chat_ai_app/core/storage/storage_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// The settings screen imports the URL policy from this library; keep that
// surface stable while the implementation lives in `base_url.dart`.
export 'package:chat_ai_app/core/ai/base_url.dart';

/// The API key read from secure storage during startup.
///
/// The platform keychain is async, so `main()` reads it once and hands the
/// value in; this keeps [apiKeyProvider] synchronous for every consumer.
final initialApiKeyProvider = Provider<String>((ref) => '');

/// Whether key persistence already failed before the app started.
///
/// `main()` overrides this with the outcome of the legacy-key migration so a
/// host without a working keychain can surface the failure on first build.
final initialKeyStorageFailedProvider = Provider<bool>((ref) => false);

/// True when the last attempt to persist the API key failed.
///
/// The key still works for the current session (the notifier keeps it in
/// memory); this signal tells the UI that it will not survive a restart.
class KeyStorageFailureNotifier extends Notifier<bool> {
  @override
  bool build() => ref.read(initialKeyStorageFailedProvider);

  void report(bool failed) => state = failed;
}

final keyStorageFailedProvider =
    NotifierProvider<KeyStorageFailureNotifier, bool>(
      KeyStorageFailureNotifier.new,
    );

/// The API key the user saved, falling back to the build-time key.
class ApiKeyNotifier extends Notifier<String> {
  @override
  String build() {
    final initial = ref.read(initialApiKeyProvider).trim();
    if (initial.isNotEmpty) return initial;
    return ApiConfig.environmentApiKey;
  }

  /// Saves [key] and reports whether secure storage accepted it.
  ///
  /// The in-memory state always updates so the key works for this session;
  /// `false` means the keychain write failed and the key will not survive a
  /// restart. [keyStorageFailedProvider] carries the same signal to the UI.
  Future<bool> save(String key) async {
    final trimmed = key.trim();
    state = trimmed;
    final failure = ref.read(keyStorageFailedProvider.notifier);
    final bool stored = await ref.read(keyStoreProvider).write(trimmed);
    failure.report(!stored);
    // An explicit, confirmed save supersedes an earlier removal. If the secure
    // write failed, keep the tombstone so a later launch cannot resurrect an
    // old plaintext key in place of the key the user just tried to save.
    if (stored) {
      await ref
          .read(sharedPreferencesProvider)
          .remove(SecureKeyStore.clearedPreferencesKey);
    }
    return stored;
  }

  /// Deletes the saved key and records that the user removed it.
  ///
  /// The tombstone is what stops [migrateLegacyKey] from re-importing the old
  /// plaintext copy on the next launch; the plaintext key itself is removed
  /// here as well so no readable copy is left behind.
  Future<void> clear() async {
    final prefs = ref.read(sharedPreferencesProvider);
    final bool deleted = await ref.read(keyStoreProvider).delete();
    await prefs.remove(SecureKeyStore.legacyPreferencesKey);
    await prefs.setBool(SecureKeyStore.clearedPreferencesKey, true);
    // A failed delete leaves the credential in the OS store; tell the UI it
    // was not a confirmed wipe.
    ref.read(keyStorageFailedProvider.notifier).report(!deleted);
    state = ApiConfig.environmentApiKey;
  }
}

final apiKeyProvider = NotifierProvider<ApiKeyNotifier, String>(
  ApiKeyNotifier.new,
);

/// Outcome of [BaseUrlNotifier.save].
class BaseUrlSaveResult {
  const BaseUrlSaveResult._({
    required this.saved,
    this.error,
    this.pendingOrigin,
  });

  const BaseUrlSaveResult.saved() : this._(saved: true);

  const BaseUrlSaveResult.invalid(BaseUrlError error)
    : this._(saved: false, error: error);

  const BaseUrlSaveResult.pending(Uri origin)
    : this._(saved: false, pendingOrigin: origin);

  /// Whether the value was written and the state updated.
  final bool saved;

  /// Why the input was rejected, when validation failed.
  final BaseUrlError? error;

  /// The target whose origin differs from the current one.
  ///
  /// Set when nothing was written because the caller must first confirm that
  /// the API key may move to a new scheme/host/port.
  final Uri? pendingOrigin;
}

/// The backend base URL the user saved, falling back to the build-time URL.
class BaseUrlNotifier extends Notifier<String> {
  /// Preferences key holding the saved base URL.
  static const String storageKey = 'ai.base_url';

  @override
  String build() {
    final prefs = ref.read(sharedPreferencesProvider);
    final stored = prefs.getString(storageKey);
    if (stored != null && stored.trim().isNotEmpty) {
      final String? normalized = normalizeBaseUrl(stored);
      if (normalized != null) return normalized;
      // A legacy or hand-edited value that predates the URL policy must never
      // receive the API key. Drop it and fall back to the build-time default.
      unawaited(prefs.remove(storageKey));
    }
    return ApiConfig.resolvedEnvironmentBaseUrl;
  }

  /// Validates, normalizes and persists [url].
  ///
  /// An empty input resets to the build-time default via [clear]. Invalid
  /// input changes nothing and returns the reason so the UI can show it.
  ///
  /// The API key is sent to whatever origin is configured, so a change to
  /// scheme, host or port is refused unless [confirmOriginChange] is true.
  /// A refusal writes nothing and reports the target as
  /// [BaseUrlSaveResult.pendingOrigin].
  Future<BaseUrlSaveResult> save(
    String url, {
    bool confirmOriginChange = false,
  }) async {
    final BaseUrlValidation validation = validateBaseUrl(url);
    if (!validation.isValid) {
      return BaseUrlSaveResult.invalid(validation.error!);
    }
    final String target =
        validation.isReset
            ? ApiConfig.resolvedEnvironmentBaseUrl
            : validation.normalized!;
    if (!confirmOriginChange && _changesOrigin(state, target)) {
      return BaseUrlSaveResult.pending(Uri.parse(target));
    }
    if (validation.isReset) {
      await clear();
    } else {
      state = target;
      await ref.read(sharedPreferencesProvider).setString(storageKey, target);
    }
    return const BaseUrlSaveResult.saved();
  }

  /// Whether moving from [current] to [target] changes the credential scope.
  static bool _changesOrigin(String current, String target) {
    final Uri? currentUri = Uri.tryParse(current);
    final Uri? targetUri = Uri.tryParse(target);
    if (currentUri == null || targetUri == null) return false;
    return currentUri.scheme != targetUri.scheme ||
        currentUri.host != targetUri.host ||
        currentUri.port != targetUri.port;
  }

  /// Resets to the build-time default.
  Future<void> clear() async {
    await ref.read(sharedPreferencesProvider).remove(storageKey);
    state = ApiConfig.resolvedEnvironmentBaseUrl;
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
  /// Preferences key holding the selected model id.
  static const String storageKey = 'ai.selected_model';

  @override
  String build() {
    final stored = ref.read(sharedPreferencesProvider).getString(storageKey);
    if (stored != null && stored.trim().isNotEmpty) return stored;
    return AiModel.defaultId;
  }

  Future<void> select(String id) async {
    state = id;
    await ref.read(sharedPreferencesProvider).setString(storageKey, id);
  }
}

final selectedModelProvider = NotifierProvider<SelectedModelNotifier, String>(
  SelectedModelNotifier.new,
);

import 'dart:async';

import 'package:chat_ai_app/core/ai/domain/ai_gateway.dart';
import 'package:chat_ai_app/core/ai/domain/api_config.dart';
import 'package:chat_ai_app/core/ai/domain/ai_model.dart';
import 'package:chat_ai_app/core/ai/domain/ai_service.dart';
import 'package:chat_ai_app/core/ai/domain/base_url.dart';
import 'package:chat_ai_app/core/domain/ports/api_key_preferences.dart';
import 'package:chat_ai_app/core/domain/ports/key_store.dart';
import 'package:chat_ai_app/core/presentation/providers/key_store_providers.dart';
import 'package:chat_ai_app/core/presentation/providers/storage_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
    return ApiConfig.usableEnvironmentApiKey;
  }

  /// Saves [key] and reports whether the key will survive a restart.
  ///
  /// The in-memory state always updates so the key works for this session;
  /// `false` means the keychain write, its read-back, or the tombstone clear
  /// could not be confirmed. [keyStorageFailedProvider] carries the signal to
  /// the UI.
  Future<bool> save(String key) async {
    final trimmed = key.trim();
    state = trimmed;
    final KeyStore store = ref.read(keyStoreProvider);
    final ApiKeyPreferences keyPreferences = ref.read(keyPreferencesProvider);
    final bool written = await store.write(trimmed);
    final KeyReadResult stored =
        written ? await store.readWithStatus() : const KeyReadResult.missing();
    final bool confirmed = written && !stored.failed && stored.value == trimmed;
    // An explicit, confirmed save supersedes an earlier removal. A failed clear
    // would make the next launch ignore this key, so it is part of success.
    final bool tombstoneCleared =
        confirmed && await keyPreferences.clearRemovalTombstone();
    final bool ok = confirmed && tombstoneCleared;
    ref.read(keyStorageFailedProvider.notifier).report(!ok);
    return ok;
  }

  /// Deletes the saved key and records that the user removed it.
  ///
  /// The tombstone is what stops [migrateLegacyKey] from re-importing the old
  /// plaintext copy on the next launch; the plaintext key itself is removed
  /// here as well so no readable copy is left behind. Success is reported only
  /// after the secure delete, the legacy removal and the tombstone are all
  /// confirmed; otherwise the UI must not claim the key was removed.
  Future<bool> clear() async {
    final ApiKeyPreferences keyPreferences = ref.read(keyPreferencesProvider);
    final KeyStore store = ref.read(keyStoreProvider);
    final bool deleted = await store.delete();
    final KeyReadResult after = await store.readWithStatus();
    final bool removed =
        deleted &&
        !after.failed &&
        (after.value == null || after.value!.trim().isEmpty);
    final bool legacyRemoved = await keyPreferences.removeLegacyKey();
    final bool tombstoned = await keyPreferences.writeRemovalTombstone();
    final bool ok = removed && legacyRemoved && tombstoned;
    // A failed delete leaves the credential in the OS store; tell the UI it
    // was not a confirmed wipe. The tombstone still stops its use.
    ref.read(keyStorageFailedProvider.notifier).report(!ok);
    state = ApiConfig.usableEnvironmentApiKey;
    return ok;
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
    this.persistenceFailed = false,
  });

  const BaseUrlSaveResult.saved() : this._(saved: true);

  const BaseUrlSaveResult.invalid(BaseUrlError error)
    : this._(saved: false, error: error);

  const BaseUrlSaveResult.pending(Uri origin)
    : this._(saved: false, pendingOrigin: origin);

  /// The value was valid but the preference write could not be confirmed.
  const BaseUrlSaveResult.notPersisted()
    : this._(saved: false, persistenceFailed: true);

  /// Whether the value was written and the state updated.
  final bool saved;

  /// Why the input was rejected, when validation failed.
  final BaseUrlError? error;

  /// The target whose origin differs from the current one.
  ///
  /// Set when nothing was written because the caller must first confirm that
  /// the API key may move to a new scheme/host/port.
  final Uri? pendingOrigin;

  /// True when [saved] is false only because the preference write failed.
  final bool persistenceFailed;
}

/// The backend base URL the user saved, falling back to the build-time URL.
class BaseUrlNotifier extends Notifier<String> {
  /// Preferences key holding the saved base URL.
  static const String storageKey = 'ai.base_url';

  @override
  String build() {
    final prefs = ref.read(sharedPreferencesProvider);
    final Object? storedValue = prefs.get(storageKey);
    final String? stored = storedValue is String ? storedValue : null;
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
      final bool cleared = await clear();
      return cleared
          ? const BaseUrlSaveResult.saved()
          : const BaseUrlSaveResult.notPersisted();
    }
    state = target;
    final bool persisted = await _persist(target);
    return persisted
        ? const BaseUrlSaveResult.saved()
        : const BaseUrlSaveResult.notPersisted();
  }

  /// Writes [value] and confirms the preference store kept it.
  Future<bool> _persist(String value) async {
    final prefs = ref.read(sharedPreferencesProvider);
    final bool accepted = await prefs.setString(storageKey, value);
    return accepted && prefs.getString(storageKey) == value;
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
  ///
  /// Returns whether the stored value was verifiably removed; a failed
  /// removal is reported so the caller does not claim the reset was saved.
  Future<bool> clear() async {
    final prefs = ref.read(sharedPreferencesProvider);
    final bool removed = await prefs.remove(storageKey);
    final bool confirmed = removed && prefs.get(storageKey) == null;
    state = ApiConfig.resolvedEnvironmentBaseUrl;
    return confirmed;
  }
}

final baseUrlProvider = NotifierProvider<BaseUrlNotifier, String>(
  BaseUrlNotifier.new,
);

/// Resolved configuration handed to the AI service.
final apiConfigProvider = Provider<ApiConfig>(
  (ref) => ApiConfig(
    baseUrl: ref.watch(baseUrlProvider),
    // The Authorization header uses this value verbatim; a build-time or
    // pasted key with surrounding whitespace must never reach the wire.
    apiKey: ref.watch(apiKeyProvider).trim(),
  ),
);

/// Builds the concrete AI backend for a resolved [ApiConfig].
///
/// `app/` installs the adapter; this library only knows the port.
final aiServiceFactoryProvider = Provider<AiService Function(ApiConfig)>(
  (ref) =>
      throw UnimplementedError(
        'aiServiceFactoryProvider must be overridden in ProviderScope',
      ),
);

/// The single AI backend used by the app.
final aiServiceProvider = Provider<AiService>((ref) {
  final service = ref.watch(aiServiceFactoryProvider)(
    ref.watch(apiConfigProvider),
  );
  ref.onDispose(service.dispose);
  return service;
});

/// The rewritten AI backend. `app/` installs the adapter behind
/// `CoreFlags.useNewAiCore`; the pre-rewrite [aiServiceProvider] stays for the
/// flag-off path.
final aiGatewayProvider = Provider<AiGateway>(
  (ref) =>
      throw UnimplementedError(
        'aiGatewayProvider must be overridden in ProviderScope',
      ),
);

/// Models the current credentials can access.
///
/// Refetches whenever the gateway is rebuilt (key or base URL change).
final aiModelsProvider = FutureProvider<List<AiModel>>((ref) async {
  final gateway = ref.watch(aiGatewayProvider);
  return gateway.listModels();
});

/// The model the user picked, persisted across launches.
class SelectedModelNotifier extends Notifier<String> {
  /// Preferences key holding the selected model id.
  static const String storageKey = 'ai.selected_model';

  @override
  String build() {
    final Object? storedValue = ref
        .read(sharedPreferencesProvider)
        .get(storageKey);
    final String? stored = storedValue is String ? storedValue : null;
    if (stored != null && stored.trim().isNotEmpty) return stored.trim();
    return AiModel.defaultId;
  }

  /// Persists [id]; returns false when the preference write was not confirmed.
  ///
  /// The in-memory choice still updates so the current session uses it.
  Future<bool> select(String id) async {
    state = id;
    final prefs = ref.read(sharedPreferencesProvider);
    final bool accepted = await prefs.setString(storageKey, id);
    return accepted && prefs.getString(storageKey) == id;
  }
}

final selectedModelProvider = NotifierProvider<SelectedModelNotifier, String>(
  SelectedModelNotifier.new,
);

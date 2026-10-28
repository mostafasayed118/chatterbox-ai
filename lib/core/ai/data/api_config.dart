import 'package:flutter/foundation.dart' show kReleaseMode;

import '../domain/base_url.dart';

/// Runtime configuration for the AI backend.
///
/// The API key is intentionally *not* compiled into the app bundle. It is
/// resolved at runtime from (in order):
///   1. the value the user saved in Settings, or
///   2. `String.fromEnvironment('RIVER_API_KEY')` for local dev runs.
///
/// A key baked into a Flutter binary is extractable from the shipped app, so
/// a store release must terminate at a backend proxy that holds the key
/// server-side. See README.md.
class ApiConfig {
  const ApiConfig({required this.baseUrl, required this.apiKey});

  /// Base URL of the OpenAI-compatible API, without a trailing slash.
  final String baseUrl;

  final String apiKey;

  /// Default River endpoint.
  static const String defaultBaseUrl = 'https://api.river.ai/v1';

  /// Key supplied at build time for local development runs.
  static const String environmentApiKey = String.fromEnvironment(
    'RIVER_API_KEY',
  );

  /// [environmentApiKey] trimmed and safe to send.
  ///
  /// A build-time credential is a debug/proxy convenience, never a store
  /// release credential: a key compiled into a distributed binary can be
  /// extracted. Release builds therefore ignore it unless the build explicitly
  /// opts in with `--dart-define=ALLOW_RIVER_API_KEY_IN_RELEASE=true`.
  /// Debug and test runs are unaffected.
  static String get usableEnvironmentApiKey {
    final String key = environmentApiKey.trim();
    if (key.isEmpty) return '';
    if (!kReleaseMode) return key;
    return const bool.fromEnvironment('ALLOW_RIVER_API_KEY_IN_RELEASE')
        ? key
        : '';
  }

  /// Base URL supplied at build time, mainly for pointing at a local proxy.
  static const String environmentBaseUrl = String.fromEnvironment(
    'RIVER_BASE_URL',
    defaultValue: defaultBaseUrl,
  );

  /// [environmentBaseUrl] after the shared URL policy.
  ///
  /// A build-time value that fails [validateBaseUrl] — for example
  /// `--dart-define=RIVER_BASE_URL=http://evil.example` — is ignored so the
  /// API key can never be sent to a host the app would reject in Settings.
  /// `http` is accepted only for the documented loopback development hosts
  /// (`localhost`, `127.0.0.1`); see `base_url.dart`.
  static String get resolvedEnvironmentBaseUrl =>
      normalizeBaseUrl(environmentBaseUrl) ?? defaultBaseUrl;

  bool get hasApiKey => apiKey.trim().isNotEmpty;

  @override
  String toString() => 'ApiConfig(baseUrl: $baseUrl, hasApiKey: $hasApiKey)';
}

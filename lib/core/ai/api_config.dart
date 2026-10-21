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

  /// Base URL supplied at build time, mainly for pointing at a local proxy.
  static const String environmentBaseUrl = String.fromEnvironment(
    'RIVER_BASE_URL',
    defaultValue: defaultBaseUrl,
  );

  bool get hasApiKey => apiKey.trim().isNotEmpty;

  @override
  String toString() => 'ApiConfig(baseUrl: $baseUrl, hasApiKey: $hasApiKey)';
}

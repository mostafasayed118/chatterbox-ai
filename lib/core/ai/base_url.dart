/// Validation and normalization for the AI backend base URL.
///
/// This lives in its own library so both the settings layer (which persists a
/// user-typed value) and the transport layer (which must not trust a stored,
/// legacy or build-time value) apply the exact same policy.
library;

/// Why a typed base URL was rejected.
enum BaseUrlError {
  invalidUrl,
  insecureScheme,
  userInfoNotAllowed,
  fragmentNotAllowed,
  missingHost,
}

/// Outcome of validating a typed base URL.
///
/// [normalized] is the value to persist (trailing slashes stripped);
/// [error] is the reason the input was rejected. An empty input yields
/// [isReset], which means "fall back to the build-time default".
class BaseUrlValidation {
  const BaseUrlValidation._({
    this.normalized,
    this.error,
    this.isReset = false,
  });

  const BaseUrlValidation.valid(String normalized)
    : this._(normalized: normalized);

  const BaseUrlValidation.invalid(BaseUrlError error) : this._(error: error);

  const BaseUrlValidation.reset() : this._(isReset: true);

  final String? normalized;
  final BaseUrlError? error;
  final bool isReset;

  bool get isValid => error == null;
}

/// Loopback hosts that may be reached over plain HTTP during development.
///
/// The exception is deliberately narrow: only an exact `localhost` or
/// `127.0.0.1` host, never a look-alike such as `localhost.evil.example`.
const Set<String> _loopbackHosts = <String>{'localhost', '127.0.0.1'};

bool _isLoopbackHost(String host) =>
    _loopbackHosts.contains(host.toLowerCase());

/// Validates and normalizes a backend base URL.
///
/// The API key is sent to whatever host is configured, so a lax URL would let
/// a typo or a hostile link exfiltrate the key. Policy:
///
///  * `https` is required for every remote host;
///  * plain `http` is accepted **only** for the loopback hosts `localhost`
///    and `127.0.0.1`, so a local proxy or model daemon can be used during
///    development (this is the one documented exception);
///  * the host must be present, with no embedded credentials, query or
///    fragment.
///
/// Trailing slashes are stripped so request paths never double up.
BaseUrlValidation validateBaseUrl(String input) {
  final String trimmed = input.trim();
  if (trimmed.isEmpty) return const BaseUrlValidation.reset();
  final Uri? uri = Uri.tryParse(trimmed);
  if (uri == null || !uri.hasScheme) {
    return const BaseUrlValidation.invalid(BaseUrlError.invalidUrl);
  }
  final bool isHttps = uri.scheme == 'https';
  final bool isLoopbackHttp = uri.scheme == 'http' && _isLoopbackHost(uri.host);
  if (!isHttps && !isLoopbackHttp) {
    return const BaseUrlValidation.invalid(BaseUrlError.insecureScheme);
  }
  if (uri.userInfo.isNotEmpty) {
    return const BaseUrlValidation.invalid(BaseUrlError.userInfoNotAllowed);
  }
  if (uri.host.isEmpty) {
    return const BaseUrlValidation.invalid(BaseUrlError.missingHost);
  }
  if (uri.hasQuery || uri.hasFragment) {
    return const BaseUrlValidation.invalid(BaseUrlError.fragmentNotAllowed);
  }
  var normalized = trimmed;
  while (normalized.endsWith('/')) {
    normalized = normalized.substring(0, normalized.length - 1);
  }
  return BaseUrlValidation.valid(normalized);
}

/// Returns [input] normalized under the shared policy, or `null` when it is
/// not an acceptable base URL (including empty input, which has no fallback
/// at the transport layer).
String? normalizeBaseUrl(String input) => validateBaseUrl(input).normalized;

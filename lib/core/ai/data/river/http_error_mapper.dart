import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../domain/ai_service.dart';

/// Maps transport failures and HTTP error responses onto [AiException].
abstract final class HttpErrorMapper {
  /// Upper bound on the bytes inspected for a provider error message. A
  /// hostile endpoint must not make the app parse an unbounded error page.
  static const int maxErrorBodyBytes = 8 * 1024;

  /// Strips C0/C1 control characters (keeping ordinary whitespace), collapses
  /// whitespace runs, trims, and caps the result at 500 characters.
  static String sanitizeMessage(String message) {
    final StringBuffer buffer = StringBuffer();
    for (final int rune in message.runes) {
      final bool isWhitespace =
          rune == 0x09 || rune == 0x0A || rune == 0x0D || rune == 0x20;
      if (!isWhitespace && (rune < 0x20 || (rune >= 0x7F && rune <= 0x9F))) {
        continue;
      }
      buffer.writeCharCode(rune);
    }
    final String collapsed =
        buffer.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
    if (collapsed.length <= 500) return collapsed;
    var end = 499;
    // Never cut between a surrogate pair: the orphaned half is not a
    // character and would render as a replacement glyph.
    final int lastKept = collapsed.codeUnitAt(end - 1);
    if (lastKept >= 0xD800 && lastKept <= 0xDBFF) end--;
    return '${collapsed.substring(0, end)}…';
  }

  /// Reads at most [maxErrorBodyBytes] from an error response body and reports
  /// whether the body was cut off.
  ///
  /// Stops and cancels the body subscription once the cap is reached, so a
  /// hostile endpoint cannot make the app buffer an unbounded error page. A
  /// truncated body is not valid JSON in practice, so callers must not surface
  /// a detail parsed from it.
  ///
  /// [timeout] bounds the read itself. Applying it to the returned future
  /// instead would leave the body subscription alive after the caller gave up.
  static Future<({String body, bool truncated})> readErrorBodyBounded(
    Stream<List<int>> source, {
    Duration? timeout,
  }) async {
    final Stream<List<int>> body =
        timeout == null
            ? source
            : source.timeout(
              timeout,
              onTimeout: (EventSink<List<int>> sink) {
                sink.addError(
                  TimeoutException('The provider stopped sending data.'),
                );
                sink.close();
              },
            );
    final List<int> bytes = <int>[];
    var truncated = false;
    await for (final List<int> chunk in body) {
      if (bytes.length + chunk.length > maxErrorBodyBytes) {
        bytes.addAll(chunk.take(maxErrorBodyBytes - bytes.length));
        truncated = true;
        break;
      }
      bytes.addAll(chunk);
    }
    return (
      body: utf8.decode(bytes, allowMalformed: true),
      truncated: truncated,
    );
  }

  /// Maps any transport-layer failure onto the typed error taxonomy.
  static AiException mapTransportError(Object error) {
    if (error is AiException) return error;
    if (error is TimeoutException) {
      return const AiException(
        AiErrorType.network,
        'The request timed out. Check your connection and try again.',
      );
    }
    if (error is http.ClientException) {
      return AiException(AiErrorType.network, sanitizeMessage(error.message));
    }
    if (error is FormatException) {
      return const AiException(
        AiErrorType.unknown,
        'Provider returned a malformed response',
      );
    }
    return const AiException(
      AiErrorType.unknown,
      'The provider sent an unexpected response.',
    );
  }

  /// Classifies an error the provider streamed inside a 200 response.
  ///
  /// In-stream errors carry no HTTP status, so the provider's own `code` /
  /// `type` is the only signal. An unrecognised code is a server failure.
  static AiErrorType providerErrorType({Object? code, Object? type}) {
    final int? numeric = switch (code) {
      final num value => value.toInt(),
      _ => switch (type) {
        final num value => value.toInt(),
        _ => null,
      },
    };
    if (numeric == 429) return AiErrorType.rateLimited;
    if (numeric == 401 || numeric == 403) return AiErrorType.unauthorized;
    final String key =
        '${_asToken(code)} ${_asToken(type)}'.trim().toLowerCase();
    if (key.isEmpty) return AiErrorType.server;
    if (_containsAny(key, _rateLimitHints)) return AiErrorType.rateLimited;
    if (_containsAny(key, _authHints)) return AiErrorType.unauthorized;
    if (_containsAny(key, _requestHints)) return AiErrorType.invalidRequest;
    return AiErrorType.server;
  }

  static const List<String> _rateLimitHints = <String>[
    'rate_limit',
    'rate limit',
    'quota',
    'too_many_requests',
  ];

  static const List<String> _authHints = <String>[
    'api_key',
    'api key',
    'authentication',
    'unauthorized',
    'permission',
    'forbidden',
  ];

  static const List<String> _requestHints = <String>[
    'invalid_request',
    'invalid request',
    'bad_request',
    'context_length',
    'context length',
  ];

  static String _asToken(Object? value) => value is String ? value : '';

  static bool _containsAny(String key, List<String> hints) =>
      hints.any(key.contains);

  /// Classifies a non-200 response and extracts a bounded error message.
  ///
  /// Takes the already-decoded body instead of an `http.Response`: building a
  /// `Response` from a string re-encodes it as Latin-1, which throws on
  /// non-ASCII provider text (Arabic, emoji) and loses the typed error.
  static AiException errorForStatus(int status, String body) {
    final type = switch (status) {
      401 || 403 => AiErrorType.unauthorized,
      429 => AiErrorType.rateLimited,
      408 => AiErrorType.network,
      >= 400 && < 500 => AiErrorType.invalidRequest,
      >= 500 => AiErrorType.server,
      _ => AiErrorType.unknown,
    };
    return AiException(type, _extractErrorMessage(body, status));
  }

  static String _extractErrorMessage(String body, int status) {
    if (body.length > maxErrorBodyBytes) {
      // Do not decode an oversized (possibly hostile) error body; the status
      // alone is a bounded, safe message.
      return 'The provider returned HTTP $status.';
    }
    var detail = '';
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        final error = decoded['error'];
        if (error is Map<String, dynamic>) {
          final message = error['message'];
          if (message is String) detail = message;
        } else if (error is String) {
          detail = error;
        }
      }
    } on FormatException {
      detail = '';
    }
    detail = sanitizeMessage(detail);
    if (detail.isEmpty) {
      return 'The provider returned HTTP $status.';
    }
    return detail;
  }
}

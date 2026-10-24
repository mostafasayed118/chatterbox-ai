import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'ai_service.dart';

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
    return '${collapsed.substring(0, 499)}…';
  }

  /// Reads at most [maxErrorBodyBytes] from an error response body and reports
  /// whether the body was cut off.
  ///
  /// Stops and cancels the body subscription once the cap is reached, so a
  /// hostile endpoint cannot make the app buffer an unbounded error page. A
  /// truncated body is not valid JSON in practice, so callers must not surface
  /// a detail parsed from it.
  static Future<({String body, bool truncated})> readErrorBodyBounded(
    Stream<List<int>> source,
  ) async {
    final List<int> bytes = <int>[];
    var truncated = false;
    await for (final List<int> chunk in source) {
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

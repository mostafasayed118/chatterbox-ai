import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../domain/ai_error.dart';
import 'http_error_mapper.dart';

/// Maps HTTP, stream and transport failures onto [AiError].
AiError mapHttpError({
  required int status,
  required String body,
  Map<String, String> headers = const <String, String>{},
}) {
  final detail = _extract(body);
  final String message;
  if (body.length > HttpErrorMapper.maxErrorBodyBytes) {
    message = 'The provider returned HTTP $status.';
  } else if (detail.message.isEmpty) {
    message = 'The provider returned HTTP $status.';
  } else {
    message = HttpErrorMapper.sanitizeMessage(detail.message);
  }

  return AiError(
    _kindFor(status, detail.code),
    message: message,
    statusCode: status,
    providerCode: detail.code,
    retryAfter: _parseRetryAfter(headers['retry-after']),
  );
}

/// Maps a machine-readable error code inside a streamed response.
AiError mapStreamError({required String code, required String message}) {
  final lower = code.toLowerCase();
  final AiErrorKind kind;
  if (lower.contains('context_length')) {
    kind = AiErrorKind.contextLength;
  } else if (lower.contains('content_filter')) {
    kind = AiErrorKind.contentFilter;
  } else if (lower.contains('insufficient_quota') ||
      lower.contains('quota_exceeded')) {
    kind = AiErrorKind.outOfCredits;
  } else if (lower.contains('rate_limit')) {
    kind = AiErrorKind.rateLimited;
  } else {
    kind = AiErrorKind.invalidRequest;
  }

  return AiError(
    kind,
    message: HttpErrorMapper.sanitizeMessage(message),
    providerCode: code,
  );
}

/// Maps a transport-level exception.
AiError mapTransportError(Object error) {
  if (error is TimeoutException) {
    return AiError(AiErrorKind.timeout, message: error.message ?? 'Timeout.');
  }
  if (error is http.ClientException) {
    return AiError(AiErrorKind.network, message: error.message);
  }
  if (error.toString().contains('SocketException')) {
    return const AiError(AiErrorKind.network, message: 'Network unavailable.');
  }
  return AiError(AiErrorKind.unknown, message: error.toString());
}

AiErrorKind _kindFor(int status, String? code) {
  final lower = (code ?? '').toLowerCase();
  if (status == 401 || status == 403) return AiErrorKind.unauthorized;
  if (status == 402) return AiErrorKind.outOfCredits;
  if (status == 408) return AiErrorKind.timeout;
  if (lower.contains('context_length')) return AiErrorKind.contextLength;
  if (lower.contains('content_filter')) return AiErrorKind.contentFilter;
  if (lower.contains('insufficient_quota') ||
      lower.contains('quota_exceeded')) {
    return AiErrorKind.outOfCredits;
  }
  if (status == 429) return AiErrorKind.rateLimited;
  if (status >= 500) return AiErrorKind.server;
  if (status >= 400 && status < 500) return AiErrorKind.invalidRequest;
  return AiErrorKind.unknown;
}

({String? code, String message}) _extract(String body) {
  if (body.isEmpty || body.length > HttpErrorMapper.maxErrorBodyBytes) {
    return (code: null, message: '');
  }
  try {
    final decoded = jsonDecode(body);
    if (decoded is Map) {
      final error = decoded['error'];
      if (error is Map) {
        return (
          code: error['code']?.toString(),
          message: error['message']?.toString() ?? '',
        );
      }
      return (
        code: decoded['code']?.toString(),
        message: decoded['message']?.toString() ?? '',
      );
    }
  } on FormatException {
    // A non-JSON body is still useful as a human-readable message.
  }
  return (code: null, message: body);
}

Duration? _parseRetryAfter(String? raw) {
  if (raw == null) return null;
  final value = raw.trim();
  if (value.isEmpty) return null;

  final seconds = int.tryParse(value);
  if (seconds != null) {
    return seconds >= 0 ? Duration(seconds: seconds) : null;
  }

  final date = _parseHttpDate(value);
  if (date == null) return null;
  final diff = date.difference(DateTime.now().toUtc());
  return diff > Duration.zero ? diff : null;
}

DateTime? _parseHttpDate(String value) {
  final rfc1123 = RegExp(
    r'^[A-Za-z]{3}, (\d{1,2}) ([A-Za-z]{3}) (\d{4}) (\d{2}):(\d{2}):(\d{2}) GMT$',
  ).firstMatch(value);
  if (rfc1123 != null) {
    return _date(
      int.parse(rfc1123[3]!),
      rfc1123[2]!,
      int.parse(rfc1123[1]!),
      int.parse(rfc1123[4]!),
      int.parse(rfc1123[5]!),
      int.parse(rfc1123[6]!),
    );
  }

  final rfc850 = RegExp(
    r'^[A-Za-z]+, (\d{2})-([A-Za-z]{3})-(\d{2}) (\d{2}):(\d{2}):(\d{2}) GMT$',
  ).firstMatch(value);
  if (rfc850 != null) {
    final twoDigit = int.parse(rfc850[3]!);
    final year = twoDigit >= 70 ? 1900 + twoDigit : 2000 + twoDigit;
    return _date(
      year,
      rfc850[2]!,
      int.parse(rfc850[1]!),
      int.parse(rfc850[4]!),
      int.parse(rfc850[5]!),
      int.parse(rfc850[6]!),
    );
  }

  final asctime = RegExp(
    r'^[A-Za-z]{3} ([A-Za-z]{3}) +(\d{1,2}) (\d{2}):(\d{2}):(\d{2}) (\d{4})$',
  ).firstMatch(value);
  if (asctime != null) {
    return _date(
      int.parse(asctime[6]!),
      asctime[1]!,
      int.parse(asctime[2]!),
      int.parse(asctime[3]!),
      int.parse(asctime[4]!),
      int.parse(asctime[5]!),
    );
  }
  return null;
}

DateTime? _date(
  int year,
  String monthName,
  int day,
  int hour,
  int minute,
  int second,
) {
  const months = <String, int>{
    'Jan': 1,
    'Feb': 2,
    'Mar': 3,
    'Apr': 4,
    'May': 5,
    'Jun': 6,
    'Jul': 7,
    'Aug': 8,
    'Sep': 9,
    'Oct': 10,
    'Nov': 11,
    'Dec': 12,
  };
  final month = months[monthName];
  if (month == null) return null;
  return DateTime.utc(year, month, day, hour, minute, second);
}

import 'dart:convert';

import 'package:chat_ai_app/core/ai/domain/ai_service.dart';
import 'package:chat_ai_app/core/ai/data/river/http_error_mapper.dart';
import 'package:flutter_test/flutter_test.dart';

String _payload(String message) => jsonEncode(<String, Object?>{
  'error': <String, Object?>{'message': message},
});

bool _hasLoneSurrogate(String value) {
  for (var i = 0; i < value.length; i++) {
    final int unit = value.codeUnitAt(i);
    if (unit >= 0xD800 && unit <= 0xDBFF) {
      if (i + 1 >= value.length) return true;
      final int next = value.codeUnitAt(i + 1);
      if (next < 0xDC00 || next > 0xDFFF) return true;
      i++;
    } else if (unit >= 0xDC00 && unit <= 0xDFFF) {
      return true;
    }
  }
  return false;
}

void main() {
  group('errorForStatus', () {
    test('maps each status onto the typed taxonomy', () {
      expect(
        HttpErrorMapper.errorForStatus(401, '').type,
        AiErrorType.unauthorized,
      );
      expect(
        HttpErrorMapper.errorForStatus(403, '').type,
        AiErrorType.unauthorized,
      );
      expect(
        HttpErrorMapper.errorForStatus(429, '').type,
        AiErrorType.rateLimited,
      );
      expect(HttpErrorMapper.errorForStatus(408, '').type, AiErrorType.network);
      expect(
        HttpErrorMapper.errorForStatus(400, '').type,
        AiErrorType.invalidRequest,
      );
      expect(HttpErrorMapper.errorForStatus(500, '').type, AiErrorType.server);
    });

    test('keeps a non-ASCII detail', () {
      final AiException error = HttpErrorMapper.errorForStatus(
        401,
        _payload('غير مصرح 🔒'),
      );

      expect(error.type, AiErrorType.unauthorized);
      expect(error.message, 'غير مصرح 🔒');
    });

    test('falls back to the status when the body has no JSON detail', () {
      final AiException error = HttpErrorMapper.errorForStatus(
        502,
        'gateway blew up',
      );

      expect(error.type, AiErrorType.server);
      expect(error.message, 'The provider returned HTTP 502.');
    });

    test('does not parse an oversized body', () {
      final AiException error = HttpErrorMapper.errorForStatus(
        400,
        'x' * (HttpErrorMapper.maxErrorBodyBytes + 1),
      );

      expect(error.type, AiErrorType.invalidRequest);
      expect(error.message, 'The provider returned HTTP 400.');
    });
  });

  group('providerErrorType', () {
    test('classifies numeric provider codes', () {
      expect(
        HttpErrorMapper.providerErrorType(code: 429),
        AiErrorType.rateLimited,
      );
      expect(
        HttpErrorMapper.providerErrorType(code: 401),
        AiErrorType.unauthorized,
      );
    });
  });

  group('sanitizeMessage', () {
    test('never splits a surrogate pair at the truncation boundary', () {
      // The emoji occupies code units 498 and 499, so a naive cut at 499
      // leaves a lone high surrogate.
      final String sanitized = HttpErrorMapper.sanitizeMessage(
        '${'a' * 498}🔒 and more text',
      );

      expect(sanitized.endsWith('…'), isTrue);
      expect(sanitized.length, lessThanOrEqualTo(500));
      final String kept = sanitized.substring(0, sanitized.length - 1);
      expect(
        _hasLoneSurrogate(kept),
        isFalse,
        reason: 'the kept text must stay well-formed UTF-16',
      );
    });

    test('keeps an emoji that sits inside the kept region', () {
      final String sanitized = HttpErrorMapper.sanitizeMessage(
        '${'ا' * 10}🔒${'b' * 600}',
      );

      expect(sanitized, contains('🔒'));
      expect(sanitized.length, lessThanOrEqualTo(500));
    });
  });

  group('readErrorBodyBounded', () {
    test('caps the read and reports truncation', () async {
      final result = await HttpErrorMapper.readErrorBodyBounded(
        Stream<List<int>>.value(
          List<int>.filled(HttpErrorMapper.maxErrorBodyBytes + 10, 0x78),
        ),
      );

      expect(result.truncated, isTrue);
      expect(result.body.length, HttpErrorMapper.maxErrorBodyBytes);
    });

    test('does not flag a body that fits exactly', () async {
      final result = await HttpErrorMapper.readErrorBodyBounded(
        Stream<List<int>>.value(
          List<int>.filled(HttpErrorMapper.maxErrorBodyBytes, 0x78),
        ),
      );

      expect(result.truncated, isFalse);
      expect(result.body.length, HttpErrorMapper.maxErrorBodyBytes);
    });

    test('decodes multi-byte text split across chunks', () async {
      final List<int> bytes = utf8.encode('مرحبا 🔒');
      final result = await HttpErrorMapper.readErrorBodyBounded(
        Stream<List<int>>.fromIterable(<List<int>>[
          bytes.sublist(0, 5),
          bytes.sublist(5),
        ]),
      );

      expect(result.truncated, isFalse);
      expect(result.body, 'مرحبا 🔒');
    });
  });
}

import 'dart:convert';

import 'package:chat_ai_app/core/ai/ai_service.dart';
import 'package:chat_ai_app/core/ai/http_error_mapper.dart';
import 'package:flutter_test/flutter_test.dart';

String _payload(String message) => jsonEncode(<String, Object?>{
  'error': <String, Object?>{'message': message},
});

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

import 'dart:async';

import 'package:chat_ai_app/core/ai/data/river/river_error_mapper.dart';
import 'package:chat_ai_app/core/ai/domain/ai_error.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  test('maps the HTTP status classes', () {
    expect(mapHttpError(status: 401, body: '').kind, AiErrorKind.unauthorized);
    expect(mapHttpError(status: 403, body: '').kind, AiErrorKind.unauthorized);
    expect(mapHttpError(status: 402, body: '').kind, AiErrorKind.outOfCredits);
    expect(
      mapHttpError(status: 404, body: '').kind,
      AiErrorKind.invalidRequest,
    );
    expect(mapHttpError(status: 408, body: '').kind, AiErrorKind.timeout);
    expect(mapHttpError(status: 429, body: '').kind, AiErrorKind.rateLimited);
    expect(mapHttpError(status: 500, body: '').kind, AiErrorKind.server);
  });

  test('recognizes a context-length 400', () {
    final error = mapHttpError(
      status: 400,
      body: '{"error":{"code":"context_length_exceeded","message":"too long"}}',
    );
    expect(error.kind, AiErrorKind.contextLength);
    expect(error.providerCode, 'context_length_exceeded');
  });

  test('classifies an exhausted quota as out of credits', () {
    final error = mapHttpError(
      status: 429,
      body: '{"error":{"code":"insufficient_quota","message":"no balance"}}',
    );
    expect(error.kind, AiErrorKind.outOfCredits);
  });

  test('classifies a content-filter stream error', () {
    final error = mapStreamError(
      code: 'content_filter',
      message: 'blocked by safety policy',
    );
    expect(error.kind, AiErrorKind.contentFilter);
  });

  test('parses Retry-After seconds and rejects malformed dates', () {
    expect(
      mapHttpError(
        status: 429,
        body: '',
        headers: const <String, String>{'retry-after': '2'},
      ).retryAfter,
      const Duration(seconds: 2),
    );
    expect(
      mapHttpError(
        status: 429,
        body: '',
        headers: const <String, String>{'retry-after': 'not-a-date'},
      ).retryAfter,
      isNull,
    );
    expect(
      mapHttpError(
        status: 429,
        body: '',
        headers: const <String, String>{
          'retry-after': 'Wed, 21 Oct 2015 07:28:00 GMT',
        },
      ).retryAfter,
      isNull,
    );
  });

  test('caps an oversized error body', () {
    final error = mapHttpError(status: 500, body: 'x' * 9000);
    expect(error.message.length, lessThanOrEqualTo(500));
  });

  test('maps transport failures', () {
    expect(
      mapTransportError(TimeoutException('slow')).kind,
      AiErrorKind.timeout,
    );
    expect(
      mapTransportError(http.ClientException('offline')).kind,
      AiErrorKind.network,
    );
    expect(mapTransportError(StateError('odd')).kind, AiErrorKind.unknown);
  });
}

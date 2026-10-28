import 'dart:async';
import 'dart:convert';

import '../../domain/ai_service.dart';
import 'http_error_mapper.dart';

/// Server-sent-event framing and response-size guards for the River API.
abstract final class SseProtocol {
  /// Upper bound on the text one streamed turn may emit.
  static const int maxResponseChars = 256 * 1024;

  /// Upper bound on a non-streamed response body.
  static const int maxResponseBytes = 512 * 1024;

  static int? asInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return null;
  }

  /// Provider fields are untrusted: a wrong runtime type must degrade to
  /// "absent" instead of throwing a `TypeError` out of the decoder.
  static String? asString(Object? value) => value is String ? value : null;

  static AiException tooLarge() => const AiException(
    AiErrorType.server,
    'The provider response was too large.',
  );

  /// Yields [source] while the cumulative byte count stays within [maxBytes].
  ///
  /// Runs before decoding/line splitting so a single endless `data:` line is
  /// cut off instead of being buffered until a newline that never arrives.
  static Stream<List<int>> capBytes(Stream<List<int>> source, int maxBytes) {
    var total = 0;
    var exceeded = false;
    return source.transform(
      StreamTransformer<List<int>, List<int>>.fromHandlers(
        handleData: (List<int> chunk, EventSink<List<int>> sink) {
          if (exceeded) return;
          total += chunk.length;
          if (total > maxBytes) {
            exceeded = true;
            sink.addError(tooLarge());
            sink.close();
            return;
          }
          sink.add(chunk);
        },
      ),
    );
  }

  /// Parses one SSE line. Returns null for keep-alives and partial frames.
  ///
  /// Throws [AiException] when the provider reports an error inside the
  /// stream, which must not look like a complete answer.
  static AiStreamEvent? decodeLine(String line) {
    final trimmed = line.trim();
    if (trimmed.isEmpty || !trimmed.startsWith('data:')) return null;
    final payload = trimmed.substring(5).trim();
    if (payload.isEmpty) return null;
    if (payload == '[DONE]') return const AiStreamEvent(done: true);
    final Object? decoded;
    try {
      decoded = jsonDecode(payload);
    } on FormatException {
      return null; // Ignore a keep-alive or a partial frame.
    }
    if (decoded is! Map<String, dynamic>) return null;
    final error = decoded['error'];
    if (error != null) {
      final String message;
      var type = AiErrorType.server;
      if (error is Map) {
        message = HttpErrorMapper.sanitizeMessage(
          asString(error['message']) ?? '',
        );
        // A 200 response can still carry a rate-limit or auth failure in its
        // body; the code is the only status signal available.
        type = HttpErrorMapper.providerErrorType(
          code: error['code'],
          type: error['type'],
        );
      } else {
        message = HttpErrorMapper.sanitizeMessage(error.toString());
      }
      throw AiException(
        type,
        message.isEmpty ? 'The provider reported an error.' : message,
      );
    }
    final choices = decoded['choices'];
    if (choices is! List || choices.isEmpty) return null;
    final choice = choices.first;
    if (choice is! Map<String, dynamic>) return null;
    final delta = choice['delta'];
    final String? finishReason = asString(choice['finish_reason']);
    // A terminal chunk may carry only finish_reason; dropping it would make a
    // complete answer look cut off when the provider omits [DONE].
    if (delta is! Map<String, dynamic> && finishReason == null) return null;
    final content = delta is Map<String, dynamic> ? delta['content'] : null;
    final reasoning =
        delta is Map<String, dynamic> ? delta['reasoning_content'] : null;
    return AiStreamEvent(
      contentDelta: asString(content) ?? '',
      reasoningDelta: asString(reasoning) ?? '',
      finishReason: finishReason,
    );
  }
}

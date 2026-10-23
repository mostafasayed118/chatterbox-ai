import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'ai_model.dart';
import 'ai_service.dart';
import 'api_config.dart';

/// AI backend for River's OpenAI-compatible inference API.
///
/// Verified against `https://api.river.ai/v1`:
///   * `GET  /v1/models`             -> `{ "data": [ { "id": "vendor/Model" } ] }`
///   * `POST /v1/chat/completions`   -> `{ "choices": [ { "message": { "content",
///                                     "reasoning_content" }, "finish_reason" } ],
///                                     "usage": { "prompt_tokens", ... } }`
///
/// Reasoning models (GLM-5.3-Flash) return their chain-of-thought in a
/// separate `reasoning_content` field and spend `completion_tokens` on it, so
/// a small `max_tokens` can leave `content` empty with `finish_reason` of
/// `length`. Callers should treat an empty `content` with a non-null
/// `reasoning` as "budget exhausted", not as a provider failure.
class RiverAiService implements AiService {
  RiverAiService({
    required ApiConfig config,
    http.Client? httpClient,
    Duration? timeout,
  }) : _config = config,
       _baseUrl = _normaliseBaseUrl(config.baseUrl),
       _client = httpClient ?? http.Client(),
       _ownsClient = httpClient == null,
       _timeout = timeout ?? const Duration(seconds: 60);

  final ApiConfig _config;

  /// Base URL without trailing slashes, so paths never double up.
  final String _baseUrl;

  final http.Client _client;
  final bool _ownsClient;

  /// Number of requests currently in flight.
  int _inFlight = 0;

  /// Set when [dispose] is called while a request is still running. The
  /// client is closed as soon as the last request settles, so a credential
  /// change does not abort a call that is already on the wire.
  bool _disposeRequested = false;

  /// Connect/read budget per request. Configurable so a test can prove the
  /// idle timeout without waiting a real minute.
  final Duration _timeout;

  static int? _asInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return null;
  }

  static String _normaliseBaseUrl(String baseUrl) {
    var normalised = baseUrl.trim();
    while (normalised.endsWith('/')) {
      normalised = normalised.substring(0, normalised.length - 1);
    }
    return normalised;
  }

  Uri _uri(String path) => Uri.parse('$_baseUrl$path');

  Map<String, String> get _headers => <String, String>{
    'Authorization': 'Bearer ${_config.apiKey}',
    'Content-Type': 'application/json',
  };

  @override
  Future<List<AiModel>> listModels() async {
    _requireKey();
    _beginRequest();
    try {
      final response = await _client
          .get(_uri('/models'), headers: _headers)
          .timeout(_timeout);
      if (response.statusCode != 200) {
        throw _errorForStatus(response);
      }
      final body = jsonDecode(response.body);
      if (body is! Map<String, dynamic>) {
        throw const AiException(
          AiErrorType.unknown,
          'Provider returned an unexpected payload',
        );
      }
      final data = body['data'];
      if (data is! List) {
        throw const AiException(
          AiErrorType.unknown,
          'Provider returned no model list',
        );
      }
      return data
          .whereType<Map<String, dynamic>>()
          .map((entry) => entry['id'])
          .whereType<String>()
          .where((id) => id.isNotEmpty)
          .map(AiModel.fromId)
          .toList(growable: false);
    } on AiException {
      rethrow;
    } on TimeoutException {
      throw const AiException(
        AiErrorType.network,
        'The request timed out. Check your connection and try again.',
      );
    } on http.ClientException catch (error) {
      throw AiException(AiErrorType.network, error.message);
    } on FormatException {
      throw const AiException(
        AiErrorType.unknown,
        'Provider returned a malformed response',
      );
    } finally {
      _endRequest();
    }
  }

  @override
  Future<AiReply> complete({
    required String modelId,
    required List<AiTurn> history,
    int maxTokens = 1024,
  }) async {
    _requireKey();
    _beginRequest();
    try {
      final response = await _client
          .post(
            _uri('/chat/completions'),
            headers: _headers,
            body: jsonEncode(<String, Object?>{
              'model': modelId,
              'messages': history
                  .map(
                    (turn) => <String, String>{
                      'role': turn.role,
                      'content': turn.content,
                    },
                  )
                  .toList(growable: false),
              'max_tokens': maxTokens,
            }),
          )
          .timeout(_timeout);
      if (response.statusCode != 200) {
        throw _errorForStatus(response);
      }
      final body = jsonDecode(response.body);
      if (body is! Map<String, dynamic>) {
        throw const AiException(
          AiErrorType.unknown,
          'Provider returned an unexpected payload',
        );
      }
      final choices = body['choices'];
      if (choices is! List || choices.isEmpty) {
        throw const AiException(
          AiErrorType.unknown,
          'Provider returned no choices',
        );
      }
      final choice = choices.first;
      if (choice is! Map<String, dynamic>) {
        throw const AiException(
          AiErrorType.unknown,
          'Provider returned a malformed choice',
        );
      }
      final message = choice['message'];
      final usage = body['usage'];
      final completionDetails =
          usage is Map<String, dynamic>
              ? usage['completion_tokens_details']
              : null;
      return AiReply(
        content:
            message is Map<String, dynamic>
                ? (message['content'] as String? ?? '')
                : '',
        reasoning:
            message is Map<String, dynamic>
                ? message['reasoning_content'] as String?
                : null,
        finishReason: choice['finish_reason'] as String?,
        promptTokens:
            usage is Map<String, dynamic>
                ? _asInt(usage['prompt_tokens'])
                : null,
        completionTokens:
            usage is Map<String, dynamic>
                ? _asInt(usage['completion_tokens'])
                : null,
        reasoningTokens:
            completionDetails is Map<String, dynamic>
                ? _asInt(completionDetails['reasoning_tokens'])
                : null,
      );
    } on AiException {
      rethrow;
    } on TimeoutException {
      throw const AiException(
        AiErrorType.network,
        'The request timed out. Check your connection and try again.',
      );
    } on http.ClientException catch (error) {
      throw AiException(AiErrorType.network, error.message);
    } on FormatException {
      throw const AiException(
        AiErrorType.unknown,
        'Provider returned a malformed response',
      );
    } finally {
      _endRequest();
    }
  }

  @override
  void dispose() {
    if (!_ownsClient) return;
    if (_inFlight > 0) {
      _disposeRequested = true;
      return;
    }
    _client.close();
  }

  @override
  Stream<AiStreamEvent> stream({
    required String modelId,
    required List<AiTurn> history,
    int maxTokens = 1024,
  }) {
    // Cancellation MUST reach the HTTP body. An `async*` generator cannot do
    // that promptly: when it is suspended in `await for` waiting for the next
    // SSE line, cancelling the outer subscription only takes effect once that
    // line arrives. A controller with an onCancel callback can cancel the body
    // subscription immediately instead.
    late final StreamController<AiStreamEvent> controller;
    // Cancelled through stopReading() and the controller's onCancel below;
    // the analyzer cannot follow the indirect cancel, so suppress the lint.
    // ignore: cancel_subscriptions
    StreamSubscription<String>? lineSubscription;
    var cancelled = false;
    var requestBegun = false;
    var requestEnded = false;

    void endRequestOnce() {
      if (!requestBegun || requestEnded) return;
      requestEnded = true;
      _endRequest();
    }

    void closeIfOpen() {
      if (!controller.isClosed) controller.close();
    }

    void addEvent(AiStreamEvent event) {
      if (cancelled || controller.isClosed) return;
      controller.add(event);
    }

    void addFailure(Object error, StackTrace stackTrace) {
      if (cancelled || controller.isClosed) return;
      controller.addError(error, stackTrace);
    }

    void stopReading() {
      final StreamSubscription<String>? subscription = lineSubscription;
      lineSubscription = null;
      if (subscription != null) unawaited(subscription.cancel());
    }

    Future<void> run() async {
      try {
        _requireKey();
      } on AiException catch (error, stackTrace) {
        addFailure(error, stackTrace);
        if (!cancelled) closeIfOpen();
        return;
      }
      requestBegun = true;
      _beginRequest();
      try {
        final request =
            http.Request('POST', _uri('/chat/completions'))
              ..headers.addAll(_headers)
              ..body = jsonEncode(<String, Object?>{
                'model': modelId,
                'messages': history
                    .map(
                      (turn) => <String, String>{
                        'role': turn.role,
                        'content': turn.content,
                      },
                    )
                    .toList(growable: false),
                'max_tokens': maxTokens,
                'stream': true,
              });

        final response = await _client.send(request).timeout(_timeout);
        if (cancelled) {
          // The listener went away while the headers were in flight; do not
          // read the body at all.
          unawaited(response.stream.listen(null).cancel());
          endRequestOnce();
          return;
        }
        if (response.statusCode != 200) {
          final body = await response.stream.bytesToString().timeout(_timeout);
          throw _errorForStatus(http.Response(body, response.statusCode));
        }

        // River streams server-sent events: lines of `data: {json}` terminated
        // by `data: [DONE]`.
        //
        // The timeout is a per-event IDLE timeout: `send()` succeeding says
        // nothing about the body, so without it a provider that sends headers
        // and then goes quiet hangs the request forever, leaving _inFlight at
        // 1 and preventing dispose() from ever closing the client.
        final lines = response.stream
            .timeout(
              _timeout,
              onTimeout: (sink) {
                sink.addError(
                  const AiException(
                    AiErrorType.network,
                    'The provider stopped sending data.',
                  ),
                );
                sink.close();
              },
            )
            .transform(utf8.decoder)
            .transform(const LineSplitter());

        lineSubscription = lines.listen(
          (line) {
            if (cancelled) return;
            final AiStreamEvent? event;
            try {
              event = _decodeLine(line);
            } on AiException catch (error, stackTrace) {
              addFailure(error, stackTrace);
              stopReading();
              closeIfOpen();
              endRequestOnce();
              return;
            }
            if (event == null) return;
            addEvent(event);
            if (event.done) {
              stopReading();
              closeIfOpen();
              endRequestOnce();
            }
          },
          onError: (Object error, StackTrace stackTrace) {
            addFailure(_classifyStreamError(error), stackTrace);
            stopReading();
            closeIfOpen();
            endRequestOnce();
          },
          onDone: () {
            // A provider that closes the stream without [DONE] still counts
            // as done.
            addEvent(const AiStreamEvent(done: true));
            closeIfOpen();
            endRequestOnce();
          },
          cancelOnError: true,
        );
      } on AiException catch (error, stackTrace) {
        addFailure(error, stackTrace);
        closeIfOpen();
        endRequestOnce();
      } on TimeoutException catch (error, stackTrace) {
        addFailure(_classifyStreamError(error), stackTrace);
        closeIfOpen();
        endRequestOnce();
      } on http.ClientException catch (error, stackTrace) {
        addFailure(_classifyStreamError(error), stackTrace);
        closeIfOpen();
        endRequestOnce();
      } on FormatException catch (error, stackTrace) {
        addFailure(_classifyStreamError(error), stackTrace);
        closeIfOpen();
        endRequestOnce();
      } catch (error, stackTrace) {
        addFailure(error, stackTrace);
        closeIfOpen();
        endRequestOnce();
      }
    }

    controller = StreamController<AiStreamEvent>(
      onListen: () => unawaited(run()),
      onCancel: () {
        cancelled = true;
        endRequestOnce();
        final StreamSubscription<String>? subscription = lineSubscription;
        lineSubscription = null;
        if (subscription != null) return subscription.cancel();
        return null;
      },
    );
    return controller.stream;
  }

  /// Parses one SSE line. Returns null for keep-alives and partial frames.
  ///
  /// Throws [AiException] when the provider reports an error inside the
  /// stream, which must not look like a complete answer.
  AiStreamEvent? _decodeLine(String line) {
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
      final message =
          error is Map ? (error['message'] as String? ?? '') : error.toString();
      throw AiException(
        AiErrorType.server,
        message.isEmpty ? 'The provider reported an error.' : message,
      );
    }
    final choices = decoded['choices'];
    if (choices is! List || choices.isEmpty) return null;
    final choice = choices.first;
    if (choice is! Map<String, dynamic>) return null;
    final delta = choice['delta'];
    if (delta is! Map<String, dynamic>) return null;
    final content = delta['content'];
    final reasoning = delta['reasoning_content'];
    return AiStreamEvent(
      contentDelta: content is String ? content : '',
      reasoningDelta: reasoning is String ? reasoning : '',
      finishReason: choice['finish_reason'] as String?,
    );
  }

  /// Maps an error from the body subscription onto the transport categories.
  Object _classifyStreamError(Object error) {
    if (error is AiException) return error;
    if (error is TimeoutException) {
      return const AiException(
        AiErrorType.network,
        'The request timed out. Check your connection and try again.',
      );
    }
    if (error is http.ClientException) {
      return AiException(AiErrorType.network, error.message);
    }
    if (error is FormatException) {
      return const AiException(
        AiErrorType.unknown,
        'Provider returned a malformed response',
      );
    }
    return error;
  }

  void _beginRequest() => _inFlight++;

  void _endRequest() {
    _inFlight--;
    if (_inFlight <= 0) {
      _inFlight = 0;
      if (_disposeRequested && _ownsClient) {
        _disposeRequested = false;
        _client.close();
      }
    }
  }

  void _requireKey() {
    if (!_config.hasApiKey) {
      throw const AiException(
        AiErrorType.notConfigured,
        'No API key configured. Add your River AI key in Settings.',
      );
    }
  }

  AiException _errorForStatus(http.Response response) {
    final status = response.statusCode;
    final type = switch (status) {
      401 || 403 => AiErrorType.unauthorized,
      429 => AiErrorType.rateLimited,
      408 => AiErrorType.network,
      >= 400 && < 500 => AiErrorType.invalidRequest,
      >= 500 => AiErrorType.server,
      _ => AiErrorType.unknown,
    };
    return AiException(type, _extractErrorMessage(response, status));
  }

  String _extractErrorMessage(http.Response response, int status) {
    var detail = '';
    try {
      final body = jsonDecode(response.body);
      if (body is Map<String, dynamic>) {
        final error = body['error'];
        if (error is Map<String, dynamic>) {
          detail = error['message'] as String? ?? '';
        } else if (error is String) {
          detail = error;
        }
      }
    } on FormatException {
      detail = '';
    }
    if (detail.trim().isEmpty) {
      return 'The provider returned HTTP $status.';
    }
    return detail;
  }
}

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../domain/ai_error.dart';
import '../../domain/ai_gateway.dart';
import '../../domain/ai_model.dart';
import '../../domain/ai_reply.dart';
import '../../domain/ai_types.dart';
import '../../domain/api_config.dart';
import 'content_text.dart';
import 'http_error_mapper.dart';
import 'retry_policy.dart';
import 'river_error_mapper.dart';
import 'river_request_mapper.dart';
import 'river_stream_mapper.dart';
import 'sse_parser.dart';

/// OpenAI-compatible River AI transport for the rewritten core.
final class RiverEngine implements AiGateway {
  RiverEngine({
    required this.config,
    http.Client? client,
    RetryPolicy? retryPolicy,
    Duration? requestTimeout,
  }) : _client = client ?? http.Client(),
       retryPolicy = retryPolicy ?? RetryPolicy(),
       _requestTimeout = requestTimeout ?? const Duration(seconds: 300);

  static const int maxResponseBytes = 8 * 1024 * 1024;
  static const int maxResponseChars = 4 * 1024 * 1024;

  final ApiConfig config;
  final http.Client _client;
  final RetryPolicy retryPolicy;
  final Duration _requestTimeout;

  /// The idle/whole-request timeout; [Duration.zero] means none.
  Duration get requestTimeout => _requestTimeout;

  @override
  Future<List<AiModel>> listModels() async {
    _requireKey();
    final response = await _sendWithRetry(() => _get(_uri('/models')));

    final decoded = _decode(response);
    final data = decoded['data'];
    if (data is! List) {
      throw const AiErrorException(
        AiError(AiErrorKind.server, message: 'The model list was malformed.'),
      );
    }

    final seen = <String>{};
    final models = <AiModel>[];
    for (final entry in data) {
      if (entry is! Map) continue;
      final id = entry['id'];
      if (id is! String || id.isEmpty || !seen.add(id)) continue;
      models.add(AiModel.fromId(id));
    }
    return models;
  }

  @override
  Future<AiReply> complete(AiRequest request) async {
    _requireKey();
    final response = await _sendWithRetry(
      () => _post(
        _uri('/chat/completions'),
        jsonEncode(buildRequestBody(request, stream: false)),
      ),
    );

    final decoded = _decode(response);
    final choices = decoded['choices'];
    if (choices is! List || choices.isEmpty) {
      throw const AiErrorException(
        AiError(
          AiErrorKind.server,
          message: 'The provider returned no answer.',
        ),
      );
    }
    final choice = choices.first;
    if (choice is! Map) {
      throw const AiErrorException(
        AiError(
          AiErrorKind.server,
          message: 'The provider answer was malformed.',
        ),
      );
    }
    final message = choice['message'];
    final content = message is Map ? contentText(message['content']) : '';
    final reasoning =
        message is Map ? message['reasoning_content']?.toString() : null;
    final usage = decoded['usage'];
    final promptTokens =
        usage is Map ? (usage['prompt_tokens'] as num?)?.toInt() : null;
    final completionTokens =
        usage is Map ? (usage['completion_tokens'] as num?)?.toInt() : null;

    return AiReply(
      content: content,
      reasoning: reasoning,
      finishReason: choice['finish_reason']?.toString(),
      promptTokens: promptTokens,
      completionTokens: completionTokens,
    );
  }

  @override
  Stream<AiEvent> stream(AiRequest request) {
    late StreamController<AiEvent> controller;
    // Cancelled by stopBody() on every terminal path and from onCancel.
    // ignore: cancel_subscriptions
    StreamSubscription<String>? bodySubscription;
    Timer? idleTimer;
    var closed = false;

    void stopBody() {
      idleTimer?.cancel();
      idleTimer = null;
      final subscription = bodySubscription;
      bodySubscription = null;
      if (subscription != null) unawaited(subscription.cancel());
    }

    void finish([AiEvent? terminal]) {
      if (closed) return;
      closed = true;
      stopBody();
      if (terminal != null) controller.add(terminal);
      unawaited(controller.close());
    }

    void fail(AiError error) => finish(AiFailure(error));

    Future<void> start() async {
      try {
        _requireKey();
        final response = await _openStreamWithRetry(
          request,
          () => closed,
          onRetry: (int attempt, int max) {
            if (!closed) {
              controller.add(
                AiNotice(AiNoticeKind.retrying, detail: '$attempt/$max'),
              );
            }
          },
        );
        if (closed) return;

        final parser = SseParser();
        final mapper = RiverStreamMapper();
        var bytes = 0;
        var chars = 0;

        void armIdleTimer() {
          idleTimer?.cancel();
          if (_requestTimeout == Duration.zero) return;
          idleTimer = Timer(_requestTimeout, () {
            if (closed) return;
            fail(
              const AiError(
                AiErrorKind.timeout,
                message: 'The provider stopped sending data.',
              ),
            );
          });
        }

        armIdleTimer();

        final counted = response.stream.map((List<int> chunk) {
          bytes += chunk.length;
          if (bytes > maxResponseBytes) throw const _ResponseTooLarge();
          return chunk;
        });
        final textStream = counted.transform(
          const Utf8Decoder(allowMalformed: true),
        );

        bodySubscription = textStream.listen(
          (String text) {
            if (closed) return;
            chars += text.length;
            if (chars > maxResponseChars) {
              fail(
                const AiError(
                  AiErrorKind.server,
                  message: 'The response was too large.',
                ),
              );
              return;
            }
            armIdleTimer();

            for (final frame in parser.add(text)) {
              for (final event in mapper.map(frame)) {
                if (closed) return;
                if (event is AiFailure) {
                  fail(event.error);
                  return;
                }
                controller.add(event);
                if (event is AiFinished) {
                  finish();
                  return;
                }
              }
            }
          },
          onError: (Object error, StackTrace stackTrace) {
            if (closed) return;
            if (error is _ResponseTooLarge) {
              fail(
                const AiError(
                  AiErrorKind.server,
                  message: 'The response was too large.',
                ),
              );
            } else {
              fail(mapTransportError(error));
            }
          },
          onDone: () {
            if (closed) return;
            for (final frame in parser.close()) {
              for (final event in mapper.map(frame)) {
                if (closed) return;
                if (event is AiFailure) {
                  fail(event.error);
                  return;
                }
                controller.add(event);
                if (event is AiFinished) {
                  finish();
                  return;
                }
              }
            }
            finish(mapper.finished ? null : const AiFinished(truncated: true));
          },
          cancelOnError: false,
        );
      } on _Canceled {
        return;
      } on _ResponseTooLarge {
        fail(
          const AiError(
            AiErrorKind.server,
            message: 'The response was too large.',
          ),
        );
      } on AiErrorException catch (error) {
        fail(error.error);
      } on TimeoutException {
        fail(
          const AiError(
            AiErrorKind.timeout,
            message: 'The provider stopped sending data.',
          ),
        );
      } catch (error) {
        fail(mapTransportError(error));
      }
    }

    controller = StreamController<AiEvent>(
      onListen: () => unawaited(start()),
      onCancel: () async {
        closed = true;
        stopBody();
      },
    );
    return controller.stream;
  }

  @override
  void dispose() {
    _client.close();
  }

  Uri _uri(String path) => Uri.parse('${config.baseUrl}$path');

  /// Fails before any request when the credentials are missing.
  ///
  /// The provider would answer 401, but the app can tell the user exactly what
  /// to fix without spending a round-trip.
  void _requireKey() {
    if (config.hasApiKey) return;
    throw const AiErrorException(
      AiError(
        AiErrorKind.notConfigured,
        message: 'No API key configured. Add your River AI key in Settings.',
      ),
    );
  }

  Map<String, String> _headers() => <String, String>{
    'Authorization': 'Bearer ${config.apiKey}',
    'Content-Type': 'application/json',
    'Accept': 'application/json',
    'User-Agent': 'ChatterBox/1.0.0',
  };

  Future<http.Response> _get(Uri uri) {
    final request =
        http.Request('GET', uri)
          ..followRedirects = false
          ..headers.addAll(_headers());
    return _sendRequest(request);
  }

  Future<http.Response> _post(Uri uri, String body) {
    final request =
        http.Request('POST', uri)
          ..followRedirects = false
          ..headers.addAll(_headers())
          ..body = body;
    return _sendRequest(request);
  }

  Future<http.Response> _sendRequest(http.Request request) async {
    final response = await _client.send(request);
    return http.Response.fromStream(response);
  }

  Map<String, String> _streamHeaders() => <String, String>{
    ..._headers(),
    'Accept': 'text/event-stream',
  };

  Map<String, Object?> _decode(http.Response response) {
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, Object?>) return decoded;
      throw const FormatException('Expected a JSON object.');
    } on FormatException {
      throw const AiErrorException(
        AiError(
          AiErrorKind.server,
          message: 'The provider returned invalid JSON.',
        ),
      );
    }
  }

  Future<http.Response> _sendOnce(
    Future<http.Response> Function() request,
  ) async {
    try {
      final future = request();
      final response =
          _requestTimeout == Duration.zero
              ? await future
              : await future.timeout(_requestTimeout);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        if (response.bodyBytes.length > maxResponseBytes) {
          throw const AiErrorException(
            AiError(AiErrorKind.server, message: 'The response was too large.'),
          );
        }
        return response;
      }
      throw AiErrorException(
        mapHttpError(
          status: response.statusCode,
          body: response.body,
          headers: response.headers,
        ),
      );
    } on AiErrorException {
      rethrow;
    } on TimeoutException {
      throw const AiErrorException(
        AiError(AiErrorKind.timeout, message: 'The request timed out.'),
      );
    } catch (error) {
      throw AiErrorException(mapTransportError(error));
    }
  }

  Future<http.Response> _sendWithRetry(
    Future<http.Response> Function() request, {
    bool Function()? canceled,
  }) async {
    var attempt = 0;
    while (true) {
      attempt++;
      try {
        return await _sendOnce(request);
      } on AiErrorException catch (error) {
        if (canceled?.call() ?? false) throw const _Canceled();
        if (!retryPolicy.shouldRetry(error.error.kind) ||
            attempt >= retryPolicy.maxAttempts) {
          rethrow;
        }
        final proceed = await _delay(
          retryPolicy.delayFor(
            attempt: attempt,
            retryAfter: error.error.retryAfter,
          ),
          canceled,
        );
        if (!proceed) throw const _Canceled();
      }
    }
  }

  Future<http.StreamedResponse> _openStreamWithRetry(
    AiRequest request,
    bool Function() canceled, {
    void Function(int attempt, int max)? onRetry,
  }) async {
    var attempt = 0;
    while (true) {
      attempt++;
      try {
        final httpRequest =
            http.Request('POST', _uri('/chat/completions'))
              ..followRedirects = false
              ..headers.addAll(_streamHeaders())
              ..body = jsonEncode(buildRequestBody(request, stream: true));
        final send = _client.send(httpRequest);
        final response =
            _requestTimeout == Duration.zero
                ? await send
                : await send.timeout(_requestTimeout);
        if (response.statusCode >= 200 && response.statusCode < 300) {
          return response;
        }
        final bounded = await HttpErrorMapper.readErrorBodyBounded(
          response.stream,
          timeout: _requestTimeout == Duration.zero ? null : _requestTimeout,
        );
        throw AiErrorException(
          mapHttpError(
            status: response.statusCode,
            body: bounded.truncated ? '' : bounded.body,
            headers: response.headers,
          ),
        );
      } on AiErrorException catch (error) {
        if (canceled()) throw const _Canceled();
        if (!retryPolicy.shouldRetry(error.error.kind) ||
            attempt >= retryPolicy.maxAttempts) {
          rethrow;
        }
        onRetry?.call(attempt, retryPolicy.maxAttempts);
        final proceed = await _delay(
          retryPolicy.delayFor(
            attempt: attempt,
            retryAfter: error.error.retryAfter,
          ),
          canceled,
        );
        if (!proceed) throw const _Canceled();
      } on TimeoutException {
        if (canceled()) throw const _Canceled();
        const error = AiError(
          AiErrorKind.timeout,
          message: 'The request timed out.',
        );
        if (!retryPolicy.shouldRetry(error.kind) ||
            attempt >= retryPolicy.maxAttempts) {
          throw const AiErrorException(error);
        }
        final proceed = await _delay(
          retryPolicy.delayFor(attempt: attempt),
          canceled,
        );
        if (!proceed) throw const _Canceled();
      } catch (error) {
        if (canceled()) throw const _Canceled();
        final mapped = mapTransportError(error);
        if (!retryPolicy.shouldRetry(mapped.kind) ||
            attempt >= retryPolicy.maxAttempts) {
          throw AiErrorException(mapped);
        }
        final proceed = await _delay(
          retryPolicy.delayFor(attempt: attempt),
          canceled,
        );
        if (!proceed) throw const _Canceled();
      }
    }
  }

  Future<bool> _delay(Duration delay, bool Function()? canceled) async {
    if (delay <= Duration.zero) return !(canceled?.call() ?? false);
    final deadline = DateTime.now().add(delay);
    while (DateTime.now().isBefore(deadline)) {
      if (canceled?.call() ?? false) return false;
      final remaining = deadline.difference(DateTime.now());
      await Future<void>.delayed(
        remaining < const Duration(milliseconds: 25)
            ? remaining
            : const Duration(milliseconds: 25),
      );
    }
    return !(canceled?.call() ?? false);
  }
}

final class _ResponseTooLarge implements Exception {
  const _ResponseTooLarge();
}

final class _Canceled implements Exception {
  const _Canceled();
}

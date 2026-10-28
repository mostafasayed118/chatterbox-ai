import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../domain/ai_model.dart';
import '../../domain/ai_service.dart';
import '../../domain/api_config.dart';
import '../../domain/base_url.dart';
import 'http_error_mapper.dart';
import 'sse_protocol.dart';
import 'sse_pump.dart';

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
       _baseUrl = normalizeBaseUrl(config.baseUrl),
       _client = httpClient ?? http.Client(),
       _ownsClient = httpClient == null,
       _timeout = timeout ?? const Duration(seconds: 60);

  final ApiConfig _config;

  /// Validated base URL without trailing slashes. Null when the configured
  /// value fails the shared URL policy: every request then fails closed
  /// instead of sending the API key to an untrusted host.
  final String? _baseUrl;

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

  /// Upper bound on a non-streamed response body.
  static const int maxResponseBytes = SseProtocol.maxResponseBytes;

  /// Upper bound on the bytes inspected for a provider error message.
  static const int maxErrorBodyBytes = HttpErrorMapper.maxErrorBodyBytes;

  /// The validated base URL, or a typed configuration failure.
  String get _resolvedBaseUrl => _baseUrl ?? (throw _invalidBaseUrl());

  static AiException _invalidBaseUrl() => const AiException(
    AiErrorType.notConfigured,
    'The backend base URL is not valid. Check it in Settings.',
  );

  Uri _uri(String path) => Uri.parse('$_resolvedBaseUrl$path');

  static Map<String, String> _turn(AiTurn turn) => <String, String>{
    'role': turn.role,
    'content': turn.content,
  };

  Map<String, String> get _headers => <String, String>{
    'Authorization': 'Bearer ${_config.apiKey}',
    'Content-Type': 'application/json',
  };

  @override
  Future<List<AiModel>> listModels() async {
    _requireKey();
    _requireBaseUrl();
    _beginRequest();
    try {
      final request = http.Request('GET', _uri('/models'))
        ..headers.addAll(_headers);
      final response = await _client.send(request).timeout(_timeout);
      if (response.statusCode != 200) {
        throw await _errorFor(response);
      }
      final body = jsonDecode(await _readBody(response));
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
      // Duplicate ids would violate DropdownButton's unique-value contract;
      // keep the first occurrence and its order.
      final List<AiModel> models = <AiModel>[];
      final Set<String> seen = <String>{};
      for (final Map<String, dynamic> entry
          in data.whereType<Map<String, dynamic>>()) {
        final String? id = SseProtocol.asString(entry['id']);
        if (id == null || id.isEmpty || !seen.add(id)) continue;
        models.add(AiModel.fromId(id));
      }
      return models;
    } on AiException {
      rethrow;
    } catch (error) {
      throw HttpErrorMapper.mapTransportError(error);
    } finally {
      _endRequest();
    }
  }

  @override
  Future<AiReply> complete({
    required String modelId,
    required List<AiTurn> history,
    int maxTokens = AiDefaults.maxTokens,
  }) async {
    _requireKey();
    _requireBaseUrl();
    _beginRequest();
    try {
      final request =
          http.Request('POST', _uri('/chat/completions'))
            ..headers.addAll(_headers)
            ..body = jsonEncode(<String, Object?>{
              'model': modelId,
              'messages': history.map(_turn).toList(growable: false),
              'max_tokens': maxTokens,
            });
      final response = await _client.send(request).timeout(_timeout);
      if (response.statusCode != 200) {
        throw await _errorFor(response);
      }
      final body = jsonDecode(await _readBody(response));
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
      return AiReply(
        content:
            message is Map<String, dynamic>
                ? (SseProtocol.asString(message['content']) ?? '')
                : '',
        reasoning:
            message is Map<String, dynamic>
                ? SseProtocol.asString(message['reasoning_content'])
                : null,
        finishReason: SseProtocol.asString(choice['finish_reason']),
        promptTokens:
            usage is Map<String, dynamic>
                ? SseProtocol.asInt(usage['prompt_tokens'])
                : null,
        completionTokens:
            usage is Map<String, dynamic>
                ? SseProtocol.asInt(usage['completion_tokens'])
                : null,
      );
    } on AiException {
      rethrow;
    } catch (error) {
      throw HttpErrorMapper.mapTransportError(error);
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
    int maxTokens = AiDefaults.maxTokens,
  }) {
    return SsePump(
      client: _client,
      timeout: _timeout,
      validate: () {
        _requireKey();
        _requireBaseUrl();
      },
      newRequest:
          (Future<void> abortTrigger) =>
              http.AbortableRequest(
                  'POST',
                  _uri('/chat/completions'),
                  abortTrigger: abortTrigger,
                )
                ..headers.addAll(_headers)
                ..body = jsonEncode(<String, Object?>{
                  'model': modelId,
                  'messages': history.map(_turn).toList(growable: false),
                  'max_tokens': maxTokens,
                  'stream': true,
                }),
      errorFor: _errorFor,
      onBegin: _beginRequest,
      onEnd: _endRequest,
    ).start();
  }

  /// Reads a non-200 body and maps it onto the typed error taxonomy.
  ///
  /// The body is read through the stream with a hard byte cap, so a hostile
  /// endpoint cannot make the app buffer an unbounded error page. A body
  /// whose declared length is already over the cap is never read at all.
  Future<AiException> _errorFor(http.StreamedResponse response) async {
    final int? contentLength = response.contentLength;
    if (contentLength != null && contentLength > maxErrorBodyBytes) {
      unawaited(response.stream.listen(null).cancel());
      // Status alone is a bounded, safe message.
      return HttpErrorMapper.errorForStatus(response.statusCode, '');
    }
    final result = await HttpErrorMapper.readErrorBodyBounded(
      response.stream,
      timeout: _timeout,
    );
    return HttpErrorMapper.errorForStatus(
      response.statusCode,
      result.truncated ? '' : result.body,
    );
  }

  /// Reads a 200 body with a hard byte cap.
  ///
  /// `http.Client.get/post` buffer the whole response before the caller can
  /// check its size, so a hostile endpoint could exhaust memory. Reading the
  /// stream directly cancels the subscription the moment the cap is exceeded,
  /// and a declared `content-length` over the cap fails before any read.
  Future<String> _readBody(http.StreamedResponse response) async {
    final int? contentLength = response.contentLength;
    if (contentLength != null && contentLength > maxResponseBytes) {
      unawaited(response.stream.listen(null).cancel());
      throw SseProtocol.tooLarge();
    }
    final BytesBuilder bytes = BytesBuilder(copy: false);
    final Stream<List<int>> stream = response.stream.timeout(
      _timeout,
      onTimeout: (EventSink<List<int>> sink) {
        sink.addError(TimeoutException('The provider stopped sending data.'));
        sink.close();
      },
    );
    await for (final List<int> chunk in stream) {
      if (bytes.length + chunk.length > maxResponseBytes) {
        // Leaving the loop cancels the body subscription.
        throw SseProtocol.tooLarge();
      }
      bytes.add(chunk);
    }
    return utf8.decode(bytes.takeBytes(), allowMalformed: true);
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

  void _requireBaseUrl() {
    if (_baseUrl == null) throw _invalidBaseUrl();
  }
}

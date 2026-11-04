import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../domain/ai_error.dart';
import '../../domain/ai_gateway.dart';
import '../../domain/ai_model.dart';
import '../../domain/ai_service.dart' show AiReply;
import '../../domain/ai_types.dart';
import '../../domain/api_config.dart';
import 'retry_policy.dart';
import 'river_error_mapper.dart';
import 'river_request_mapper.dart';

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

  final ApiConfig config;
  final http.Client _client;
  final RetryPolicy retryPolicy;
  final Duration _requestTimeout;

  @override
  Future<List<AiModel>> listModels() async {
    final response = await _send(
      () => _client.get(_uri('/models'), headers: _headers()),
    );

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
    final response = await _send(
      () => _client.post(
        _uri('/chat/completions'),
        headers: _headers(),
        body: jsonEncode(buildRequestBody(request, stream: false)),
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
    final content = message is Map ? message['content']?.toString() ?? '' : '';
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
    throw UnimplementedError('Streaming lands in Task 11.');
  }

  @override
  void dispose() {
    _client.close();
  }

  Uri _uri(String path) => Uri.parse('${config.baseUrl}$path');

  Map<String, String> _headers() => <String, String>{
    'Authorization': 'Bearer ${config.apiKey}',
    'Content-Type': 'application/json',
    'Accept': 'application/json',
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

  Future<http.Response> _send(Future<http.Response> Function() request) async {
    try {
      final future = request();
      final response =
          _requestTimeout == Duration.zero
              ? await future
              : await future.timeout(_requestTimeout);
      if (response.statusCode >= 200 && response.statusCode < 300) {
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
}

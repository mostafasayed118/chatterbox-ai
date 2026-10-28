import 'dart:async';
import 'dart:convert';

import 'package:chat_ai_app/core/ai/domain/ai_service.dart';
import 'package:chat_ai_app/core/ai/domain/api_config.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

const ApiConfig riverConfig = ApiConfig(
  baseUrl: 'https://api.river.ai/v1',
  apiKey: 'test-key',
);

const ApiConfig riverConfigWithoutKey = ApiConfig(
  baseUrl: 'https://api.river.ai/v1',
  apiKey: '',
);

const List<AiTurn> riverHistory = <AiTurn>[
  AiTurn(role: 'user', content: 'Hi'),
  AiTurn(role: 'assistant', content: 'Hello!'),
];

const String knownModelsPayload = '''
{
  "object": "list",
  "data": [
    {
      "id": "deepseek-ai/DeepSeek-V4.1-Flash",
      "object": "model",
      "owned_by": "river"
    },
    {
      "id": "deepseek-ai/DeepSeek-V4.1-Flash-1017",
      "object": "model",
      "owned_by": "river"
    },
    {
      "id": "zai-org/GLM-5.3-Flash",
      "object": "model",
      "owned_by": "river"
    },
    {
      "id": "nvidia/NVIDIA-Nemotron-3.5-Super-VL-120B-A12B-NVFP4",
      "object": "model",
      "owned_by": "river"
    }
  ]
}
''';

const String modelsWithUnknownPayload = '''
{
  "object": "list",
  "data": [
    {
      "id": "deepseek-ai/DeepSeek-V4.1-Flash",
      "object": "model",
      "owned_by": "river"
    },
    {
      "id": "deepseek-ai/DeepSeek-V4.1-Flash-1017",
      "object": "model",
      "owned_by": "river"
    },
    {
      "id": "zai-org/GLM-5.3-Flash",
      "object": "model",
      "owned_by": "river"
    },
    {
      "id": "nvidia/NVIDIA-Nemotron-3.5-Super-VL-120B-A12B-NVFP4",
      "object": "model",
      "owned_by": "river"
    },
    {
      "id": "some-vendor/Brand-New-Model",
      "object": "model",
      "owned_by": "river"
    }
  ]
}
''';

const String chatPayload = '''
{
  "id": "chatcmpl-abc123",
  "object": "chat.completion",
  "model": "zai-org/GLM-5.3-Flash",
  "choices": [
    {
      "index": 0,
      "message": {
        "role": "assistant",
        "content": "Hello there, nice to meet you!",
        "reasoning_content": "The user has given me..."
      },
      "finish_reason": "stop"
    }
  ],
  "usage": {
    "prompt_tokens": 19,
    "completion_tokens": 28,
    "total_tokens": 47,
    "prompt_tokens_details": {"cached_tokens": 0},
    "completion_tokens_details": {"reasoning_tokens": 18}
  }
}
''';

const String budgetExhaustedPayload = '''
{
  "id": "chatcmpl-def456",
  "object": "chat.completion",
  "model": "zai-org/GLM-5.3-Flash",
  "choices": [
    {
      "index": 0,
      "message": {
        "role": "assistant",
        "content": "",
        "reasoning_content": "Let me think about this some more..."
      },
      "finish_reason": "length"
    }
  ],
  "usage": {
    "prompt_tokens": 12,
    "completion_tokens": 128
  }
}
''';

const List<(int, AiErrorType)> statusCases = <(int, AiErrorType)>[
  (401, AiErrorType.unauthorized),
  (403, AiErrorType.unauthorized),
  (429, AiErrorType.rateLimited),
  (400, AiErrorType.invalidRequest),
  (500, AiErrorType.server),
];

/// A [http.Client] that records whether [close] was called.
class ClosableClient extends http.BaseClient {
  ClosableClient(this._handler);

  final Future<http.Response> Function(http.BaseRequest request) _handler;

  bool isClosed = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final http.Response response = await _handler(request);
    return http.StreamedResponse(
      http.ByteStream.fromBytes(response.bodyBytes),
      response.statusCode,
      headers: response.headers,
    );
  }

  @override
  void close() {
    isClosed = true;
  }
}

http.Response errorResponse(int status, String message) => http.Response(
  jsonEncode(<String, Object?>{
    'error': <String, Object?>{
      'message': message,
      'type': 'invalid_request_error',
      'code': null,
    },
  }),
  status,
);

String errorPayload(String message) => jsonEncode(<String, Object?>{
  'error': <String, Object?>{'message': message},
});

http.Response utf8ErrorResponse(int status, String message) => http
    .Response.bytes(
  utf8.encode(errorPayload(message)),
  status,
  headers: <String, String>{'content-type': 'application/json; charset=utf-8'},
);

Future<AiException> expectAiException(Future<Object?> Function() call) async {
  try {
    await call();
  } on AiException catch (error) {
    return error;
  }
  fail('Expected the call to throw an AiException.');
}

/// Emits `data: ` followed by an endless line that never contains a newline.
Stream<List<int>> endlessDataLine() async* {
  yield utf8.encode('data: ');
  while (true) {
    yield List<int>.filled(4 * 1024, 0x61);
  }
}

/// Emits an endless JSON-ish body and reports when it is cancelled.
Stream<List<int>> endlessResponseBody({
  required void Function() onChunk,
  required void Function() onCancel,
  int chunkSize = 64 * 1024,
}) async* {
  try {
    while (true) {
      onChunk();
      yield List<int>.filled(chunkSize, 0x78);
    }
  } finally {
    onCancel();
  }
}

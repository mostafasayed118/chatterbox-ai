import 'dart:convert';

import '../../domain/ai_types.dart';

/// Builds the OpenAI-compatible JSON body for [request].
Map<String, Object?> buildRequestBody(
  AiRequest request, {
  required bool stream,
}) {
  return <String, Object?>{
    'model': request.modelId,
    'messages': <Object?>[
      for (final message in request.messages) _message(message),
    ],
    'stream': stream,
    if (stream) 'stream_options': <String, Object?>{'include_usage': true},
    if (request.options.maxTokens != null)
      'max_tokens': request.options.maxTokens,
    if (request.options.temperature != null)
      'temperature': request.options.temperature,
    if (request.options.topP != null) 'top_p': request.options.topP,
    if (request.options.seed != null) 'seed': request.options.seed,
    if (request.options.stop != null && request.options.stop!.isNotEmpty)
      'stop': request.options.stop,
  };
}

Map<String, Object?> _message(AiMessage message) => <String, Object?>{
  'role': message.role.name,
  'content': <Object?>[for (final part in message.parts) _part(part)],
};

Map<String, Object?> _part(AiPart part) => switch (part) {
  TextPart(:final String text) => <String, Object?>{
    'type': 'text',
    'text': text,
  },
  ImagePart(:final bytes, :final mime) => <String, Object?>{
    'type': 'image_url',
    'image_url': <String, Object?>{
      'url': 'data:$mime;base64,${base64Encode(bytes)}',
    },
  },
};

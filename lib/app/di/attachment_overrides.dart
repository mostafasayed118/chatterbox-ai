import 'dart:typed_data';

import 'package:chat_ai_app/core/ai/domain/ai_gateway.dart';
import 'package:chat_ai_app/core/ai/domain/ai_service.dart';
import 'package:chat_ai_app/core/ai/domain/ai_types.dart';
import 'package:chat_ai_app/features/chat/domain/entities/draft_attachment.dart';
import 'package:chat_ai_app/features/chat/domain/ports/vision_describer_port.dart';

/// Asks the first vision-capable catalog model to describe an image.
final class GatewayVisionDescriber implements VisionDescriberPort {
  const GatewayVisionDescriber(this._gateway);

  static const String prompt =
      'Extract all text visible in this image, then describe the image for a '
      'text-only model. Be concise but complete.';

  final AiGateway _gateway;

  @override
  Future<String> describe(
    Uint8List bytes, {
    required String mime,
    required String modelId,
  }) async {
    final AiReply reply = await _gateway.complete(
      AiRequest(
        modelId: modelId,
        messages: <AiMessage>[
          AiMessage(
            role: AiRole.user,
            parts: <AiPart>[
              const TextPart(prompt),
              ImagePart(bytes: bytes, mime: mime),
            ],
          ),
        ],
      ),
    );
    final String description = reply.content.trim();
    if (description.isEmpty) {
      throw const UnsupportedAttachment(
        'The vision model returned no description.',
      );
    }
    return description;
  }
}

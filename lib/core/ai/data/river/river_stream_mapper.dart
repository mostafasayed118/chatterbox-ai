import 'dart:convert';

import '../../domain/ai_types.dart';
import 'content_text.dart';
import 'river_error_mapper.dart';
import 'sse_parser.dart';

/// Maps parsed SSE frames onto the core's [AiEvent] stream.
final class RiverStreamMapper {
  String? finishReason;
  bool finished = false;

  List<AiEvent> map(SseFrame frame) {
    return switch (frame) {
      SseComment() => const <AiEvent>[],
      SseDone() => _done(),
      SseData(:final String data) => _data(data),
    };
  }

  List<AiEvent> _done() {
    finished = true;
    return <AiEvent>[AiFinished(finishReason: finishReason)];
  }

  List<AiEvent> _data(String data) {
    final Object? decoded;
    try {
      decoded = jsonDecode(data);
    } on FormatException {
      return const <AiEvent>[
        AiNotice(AiNoticeKind.parseError, detail: 'Unreadable SSE payload.'),
      ];
    }
    if (decoded is! Map) {
      return const <AiEvent>[
        AiNotice(AiNoticeKind.parseError, detail: 'Non-object SSE payload.'),
      ];
    }

    final events = <AiEvent>[];
    final error = decoded['error'];
    if (error is Map) {
      return <AiEvent>[
        AiFailure(
          mapStreamError(
            code: error['code']?.toString() ?? '',
            message: error['message']?.toString() ?? '',
          ),
        ),
      ];
    }

    final usage = decoded['usage'];
    if (usage is Map) {
      events.add(
        AiUsage(
          promptTokens: (usage['prompt_tokens'] as num?)?.toInt(),
          completionTokens: (usage['completion_tokens'] as num?)?.toInt(),
        ),
      );
    }

    final choices = decoded['choices'];
    if (choices is List) {
      for (final choice in choices) {
        if (choice is! Map) continue;
        final delta = choice['delta'];
        if (delta is Map) {
          final content = contentText(delta['content']);
          final reasoning = delta['reasoning_content']?.toString() ?? '';
          if (content.isNotEmpty || reasoning.isNotEmpty) {
            events.add(AiDelta(content: content, reasoning: reasoning));
          }
        }

        final finish = choice['finish_reason']?.toString();
        if (finish != null) {
          finishReason = finish;
          if (finish == 'content_filter') {
            events.add(const AiNotice(AiNoticeKind.contentFilter));
          } else if (finish == 'length') {
            events.add(const AiNotice(AiNoticeKind.length));
          }
        }
      }
    } else if (usage is! Map) {
      events.add(
        const AiNotice(
          AiNoticeKind.parseError,
          detail: 'The frame had neither choices nor usage.',
        ),
      );
    }

    return events;
  }
}

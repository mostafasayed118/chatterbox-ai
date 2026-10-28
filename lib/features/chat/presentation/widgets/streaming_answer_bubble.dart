import 'package:chat_ai_app/core/presentation/theme/app_theme.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/chat_provider.dart';
import 'package:chat_ai_app/features/chat/domain/entities/chat_state.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/streaming_answer.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/answer_parts.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The answer currently arriving. Watches [streamingAnswerProvider] alone, so
/// a token rebuilds this bubble and nothing else in the transcript.
///
/// Rendered as plain text: re-parsing markdown on every token exceeds a frame
/// budget and resets the selection. The complete answer arrives as a normal
/// [MessageBubble] when the stream terminates.
class StreamingAnswerBubble extends ConsumerWidget {
  const StreamingAnswerBubble({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeId = ref.watch(
      chatProvider.select((ChatState state) => state.activeId),
    );
    final answer = ref.watch(streamingAnswerProvider);
    if (answer == null || answer.conversationId != activeId || answer.isEmpty) {
      return const SizedBox.shrink();
    }

    final l10n = AppLocalizations.of(context);
    // Both app themes register ChatPalette.
    final palette = Theme.of(context).extension<ChatPalette>()!;
    final background = palette.assistantBubble;
    final foreground = palette.onAssistantBubble;

    return Semantics(
      label: l10n.aiSaid,
      child: AnswerBubbleFrame(
        outgoing: false,
        background: background,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (answer.reasoning.trim().isNotEmpty) ...[
              ReasoningPanel(text: answer.reasoning.trim()),
              const SizedBox(height: 6),
            ],
            if (answer.text.isNotEmpty)
              Text(
                answer.text,
                style: TextStyle(
                  fontSize: FontSize.small,
                  fontWeight: FontWeight.w400,
                  color: foreground,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

import 'package:chat_ai_app/core/ai/domain/ai_service.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';

/// Bounds the transcript sent back to the provider.
///
/// Long threads would otherwise grow the request (and its cost) without limit.
abstract final class ChatHistoryWindow {
  static const int maxTurns = 40;
  static const int maxChars = 24000;

  /// Builds the provider turns for [messages], keeping the newest context.
  ///
  /// A non-empty [systemPrompt] becomes exactly one leading `system` turn;
  /// whitespace-only instructions are treated as unset and are not sent.
  /// Error bubbles are not sent back. The newest turn is always included, even
  /// if it alone exceeds the character cap.
  static List<AiTurn> build(
    List<Message> messages, {
    String systemPrompt = '',
  }) {
    final prompt = systemPrompt.trim();
    final usable = messages
        .where((message) => message.status != MessageStatus.error)
        .toList(growable: false);
    if (usable.isEmpty) {
      return prompt.isEmpty
          ? const <AiTurn>[]
          : <AiTurn>[AiTurn(role: 'system', content: prompt)];
    }

    // Walk backwards from the newest turn so the trim keeps the most recent
    // context.
    var chars = 0;
    var start = usable.length;
    for (var i = usable.length - 1; i >= 0; i--) {
      final message = usable[i];
      final nextChars = chars + message.text.length;
      final nextTurns = usable.length - i;
      final fits = nextChars <= maxChars && nextTurns <= maxTurns;
      if (!fits && i != usable.length - 1) break;
      chars = nextChars;
      start = i;
    }

    // A window that begins with an assistant answer would send a reply without
    // the user turn that prompted it; drop that orphan instead of splitting
    // the pair.
    if (start < usable.length && !usable[start].isUser) start++;

    return <AiTurn>[
      if (prompt.isNotEmpty) AiTurn(role: 'system', content: prompt),
      for (var i = start; i < usable.length; i++)
        AiTurn(
          role: usable[i].isUser ? 'user' : 'assistant',
          content: usable[i].text,
        ),
    ];
  }
}

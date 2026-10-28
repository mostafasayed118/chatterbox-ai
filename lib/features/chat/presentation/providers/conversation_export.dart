import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';

/// Renders a saved thread as Markdown: one `##` section per persisted turn,
/// separated by one blank line.
///
/// [fallbackTitle] is used for a thread that has no title yet, so an export is
/// never headed by an empty `#`.
String conversationToMarkdown(
  Conversation conversation, {
  required String fallbackTitle,
}) {
  final buffer = StringBuffer('# ${conversation.title ?? fallbackTitle}');
  for (final message in conversation.messages) {
    buffer
      ..write('\n\n')
      ..write(message.isUser ? '## You' : '## Assistant')
      ..write('\n')
      ..write(message.text);
  }
  return buffer.toString();
}

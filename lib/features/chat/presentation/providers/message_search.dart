import 'package:chat_ai_app/features/chat/domain/entities/message.dart';

/// One message that contains the search query, with a short excerpt.
final class MessageMatch {
  const MessageMatch({
    required this.index,
    required this.message,
    required this.snippet,
  });

  final int index;
  final Message message;
  final String snippet;
}

/// Finds [query] inside the loaded transcript, case-insensitively.
///
/// Only the messages in memory are searched; the screen loads older pages as
/// the user scrolls, so the sheet is honest about what it can see.
List<MessageMatch> searchMessages(
  List<Message> messages,
  String query, {
  int limit = 50,
}) {
  final needle = query.trim().toLowerCase();
  if (needle.isEmpty) return const <MessageMatch>[];
  final out = <MessageMatch>[];
  for (var i = 0; i < messages.length; i++) {
    final message = messages[i];
    final haystack = message.text.toLowerCase();
    final at = haystack.indexOf(needle);
    if (at < 0) continue;
    out.add(
      MessageMatch(
        index: i,
        message: message,
        snippet: _snippet(message.text, at, needle.length),
      ),
    );
    if (out.length >= limit) break;
  }
  return out;
}

String _snippet(String text, int at, int length) {
  const window = 60;
  final start = at - window < 0 ? 0 : at - window;
  final end =
      at + length + window > text.length ? text.length : at + length + window;
  final body =
      text.substring(start, end).replaceAll(RegExp(r'\s+'), ' ').trim();
  return '${start > 0 ? '…' : ''}$body${end < text.length ? '…' : ''}';
}

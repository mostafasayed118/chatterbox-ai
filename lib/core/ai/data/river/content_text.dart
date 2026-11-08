import 'dart:convert';

/// Extracts visible text from an OpenAI-compatible message/delta content.
///
/// Some providers return a string; others return a list of parts such as
/// `[{"type":"text","text":"..."}]` (or plain strings), and some stringify
/// that list into the content field. Calling `toString()` on the list used to
/// leak the raw JSON into the answer bubble.
String contentText(Object? content) {
  if (content is String) {
    final trimmed = content.trim();
    if (trimmed.startsWith('[') && trimmed.endsWith(']')) {
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is List) return contentText(decoded);
      } on FormatException {
        // Not a parts array; keep the text as the provider sent it.
      }
    }
    return content;
  }
  if (content is List) {
    final buffer = StringBuffer();
    for (final part in content) {
      if (part is String) {
        buffer.write(part);
        continue;
      }
      if (part is Map) {
        final text = part['text'];
        if (text is String) buffer.write(text);
      }
    }
    return buffer.toString();
  }
  return content?.toString() ?? '';
}

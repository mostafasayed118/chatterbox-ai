/// Extracts visible text from an OpenAI-compatible message/delta content.
///
/// Some providers return a string; others return a list of parts such as
/// `[{"type":"text","text":"..."}]` (or plain strings). Calling `toString()`
/// on the list used to leak the raw JSON into the answer bubble.
String contentText(Object? content) {
  if (content is String) return content;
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

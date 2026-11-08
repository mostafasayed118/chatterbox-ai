/// One parsed server-sent-events frame.
sealed class SseFrame {
  const SseFrame();
}

/// A `data:` frame. Multi-line data is already joined with `\n`.
final class SseData extends SseFrame {
  const SseData(this.data);

  final String data;

  @override
  String toString() => 'SseData(${data.length} chars)';
}

/// A comment/keep-alive frame.
final class SseComment extends SseFrame {
  const SseComment(this.text);

  final String text;

  @override
  String toString() => 'SseComment($text)';
}

/// The provider's `[DONE]` sentinel.
final class SseDone extends SseFrame {
  const SseDone();

  @override
  String toString() => 'SseDone()';
}

/// Incremental parser for the SSE wire format.
///
/// It tolerates a frame (or even a UTF-8 chunk) split at any byte boundary,
/// `\n`/`\r\n` line endings, comments, `event:`/`id:`/`retry:` fields, and
/// multi-line `data:` payloads.
final class SseParser {
  SseParser({this.maxBufferChars = 4 * 1024 * 1024});

  final int maxBufferChars;
  final StringBuffer _pending = StringBuffer();
  final List<String> _lines = <String>[];

  /// Feeds one decoded chunk and returns every frame completed by it.
  List<SseFrame> add(String chunk) {
    _pending.write(chunk);
    final frames = <SseFrame>[];
    var text = _pending.toString();
    var newline = text.indexOf('\n');

    while (newline >= 0) {
      var line = text.substring(0, newline);
      if (line.endsWith('\r')) line = line.substring(0, line.length - 1);
      text = text.substring(newline + 1);
      _handleLine(line, frames);
      newline = text.indexOf('\n');
    }

    _pending
      ..clear()
      ..write(text);

    if (_pending.length > maxBufferChars) {
      throw FormatException(
        'SSE frame exceeded $maxBufferChars characters without a newline.',
      );
    }
    return frames;
  }

  /// Flushes a pending partial frame at the end of the connection.
  List<SseFrame> close() {
    final frames = <SseFrame>[];
    final rest = _pending.toString();
    _pending.clear();
    if (rest.isNotEmpty) {
      var line = rest;
      if (line.endsWith('\r')) line = line.substring(0, line.length - 1);
      _handleLine(line, frames);
    }
    _emit(frames);
    return frames;
  }

  void _handleLine(String line, List<SseFrame> frames) {
    if (line.isEmpty) {
      _emit(frames);
      return;
    }
    // Comments, data and the ignored fields are all buffered until the blank
    // separator; this is what makes a multi-line data frame work.
    _lines.add(line);
  }

  void _emit(List<SseFrame> frames) {
    if (_lines.isEmpty) return;

    final data = <String>[];
    final comments = <String>[];
    for (final line in _lines) {
      if (line.startsWith('data:')) {
        var value = line.substring(5);
        if (value.startsWith(' ')) value = value.substring(1);
        data.add(value);
      } else if (line.startsWith(':')) {
        comments.add(line.substring(1).trimLeft());
      }
    }
    _lines.clear();

    if (data.isNotEmpty) {
      final value = data.join('\n');
      frames.add(value.trim() == '[DONE]' ? const SseDone() : SseData(value));
    } else if (comments.isNotEmpty) {
      frames.add(SseComment(comments.join('\n')));
    }
  }
}

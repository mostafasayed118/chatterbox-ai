import 'dart:async';
import 'dart:convert';

/// Bounds and sanitizes provider error text.
abstract final class HttpErrorMapper {
  /// Upper bound on the bytes inspected for a provider error message. A
  /// hostile endpoint must not make the app parse an unbounded error page.
  static const int maxErrorBodyBytes = 8 * 1024;

  /// Strips C0/C1 control characters (keeping ordinary whitespace), collapses
  /// whitespace runs, trims, and caps the result at 500 characters.
  static String sanitizeMessage(String message) {
    final StringBuffer buffer = StringBuffer();
    for (final int rune in message.runes) {
      final bool isWhitespace =
          rune == 0x09 || rune == 0x0A || rune == 0x0D || rune == 0x20;
      if (!isWhitespace && (rune < 0x20 || (rune >= 0x7F && rune <= 0x9F))) {
        continue;
      }
      buffer.writeCharCode(rune);
    }
    final String collapsed =
        buffer.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
    if (collapsed.length <= 500) return collapsed;
    var end = 499;
    // Never cut between a surrogate pair: the orphaned half is not a
    // character and would render as a replacement glyph.
    final int lastKept = collapsed.codeUnitAt(end - 1);
    if (lastKept >= 0xD800 && lastKept <= 0xDBFF) end--;
    return '${collapsed.substring(0, end)}…';
  }

  /// Reads at most [maxErrorBodyBytes] from an error response body and reports
  /// whether the body was cut off.
  ///
  /// Stops and cancels the body subscription once the cap is reached, so a
  /// hostile endpoint cannot make the app buffer an unbounded error page. A
  /// truncated body is not valid JSON in practice, so callers must not surface
  /// a detail parsed from it.
  ///
  /// [timeout] bounds the read itself. Applying it to the returned future
  /// instead would leave the body subscription alive after the caller gave up.
  static Future<({String body, bool truncated})> readErrorBodyBounded(
    Stream<List<int>> source, {
    Duration? timeout,
  }) async {
    final Stream<List<int>> body =
        timeout == null
            ? source
            : source.timeout(
              timeout,
              onTimeout: (EventSink<List<int>> sink) {
                sink.addError(
                  TimeoutException('The provider stopped sending data.'),
                );
                sink.close();
              },
            );
    final List<int> bytes = <int>[];
    var truncated = false;
    await for (final List<int> chunk in body) {
      if (bytes.length + chunk.length > maxErrorBodyBytes) {
        bytes.addAll(chunk.take(maxErrorBodyBytes - bytes.length));
        truncated = true;
        break;
      }
      bytes.addAll(chunk);
    }
    return (
      body: utf8.decode(bytes, allowMalformed: true),
      truncated: truncated,
    );
  }
}

import '../ports/web_search_port.dart';

/// The system message that carries search results into the model's context.
///
/// The user's own bubble is untouched; the model sees the results first and
/// is told to cite them, so an answer quotes [1], [2] instead of pretending
/// the snippets are its memory.
String buildWebSearchContext(String query, List<WebSearchResult> results) {
  final buffer =
      StringBuffer()
        ..writeln('Web search results for: $query')
        ..writeln(
          'Use these results when they answer the question and cite them as [1], '
          '[2], ... in the reply. If they do not contain the answer, say so '
          'briefly and answer from your own knowledge.',
        );
  for (var i = 0; i < results.length; i++) {
    final WebSearchResult result = results[i];
    buffer
      ..writeln()
      ..writeln('[${i + 1}] ${result.title}')
      ..writeln(result.url);
    if (result.snippet.isNotEmpty) buffer.writeln(result.snippet);
  }
  return buffer.toString().trimRight();
}

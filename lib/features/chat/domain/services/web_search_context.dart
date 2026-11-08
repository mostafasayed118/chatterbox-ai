import '../ports/web_search_port.dart';

/// The block that carries search results into the model's context.
///
/// The user's own bubble is untouched; the newest question gets this block
/// prepended so the model cannot treat it as an unused system aside. The model
/// is told to cite the results, so an answer quotes [1], [2] instead of
/// pretending the snippets are its memory.
String buildWebSearchContext(String query, List<WebSearchResult> results) {
  final buffer =
      StringBuffer()
        ..writeln('Web search results for: $query')
        ..writeln(
          'The user\'s question follows. Answer it using these results, and '
          'cite each fact you take from them as [1], [2], ... Do not claim you '
          'lack internet access while these results are present. If they do '
          'not contain the answer, say so briefly and answer from your own '
          'knowledge.',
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

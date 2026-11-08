/// One organic web result the model may cite.
final class WebSearchResult {
  const WebSearchResult({
    required this.title,
    required this.url,
    required this.snippet,
  });

  final String title;
  final String url;
  final String snippet;

  @override
  String toString() => 'WebSearchResult($url)';
}

/// Raised when the search backend cannot answer (network, HTTP, unreadable
/// page). An empty result list is not a failure: the web simply had no match.
final class WebSearchFailure implements Exception {
  const WebSearchFailure(this.message);

  final String message;

  @override
  String toString() => 'WebSearchFailure($message)';
}

/// Fetches a short list of results for one query.
abstract interface class WebSearchPort {
  Future<List<WebSearchResult>> search(String query, {int limit = 5});
}

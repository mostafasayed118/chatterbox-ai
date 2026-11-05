import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../domain/ports/web_search_port.dart';

/// Brave Search API client.
///
/// Brave is a keyed API: the app cannot scrape a results page, because every
/// keyless engine challenged or served unrelated cached results when tested
/// repeatedly. The key is stored like the model key (secure storage) and stays
/// optional: without it the globe explains how to enable search.
final class BraveSearchAdapter implements WebSearchPort {
  BraveSearchAdapter({
    required this.apiKey,
    http.Client? client,
    this.timeout = _timeout,
  }) : _client = client ?? http.Client();

  static const Duration _timeout = Duration(seconds: 12);
  static const String endpoint =
      'https://api.search.brave.com/res/v1/web/search';

  final String apiKey;
  final http.Client _client;
  final Duration timeout;

  @override
  Future<List<WebSearchResult>> search(String query, {int limit = 5}) async {
    final String trimmed = query.trim();
    if (trimmed.isEmpty || apiKey.trim().isEmpty) {
      return const <WebSearchResult>[];
    }
    final Uri uri = Uri.https(
      'api.search.brave.com',
      '/res/v1/web/search',
      <String, String>{
        'q': trimmed,
        'count': '${limit.clamp(1, 20)}',
        'text_decorations': 'false',
        'safesearch': 'moderate',
      },
    );

    final http.Response response;
    try {
      response = await _client
          .get(
            uri,
            headers: <String, String>{
              'Accept': 'application/json',
              'X-Subscription-Token': apiKey.trim(),
            },
          )
          .timeout(timeout);
    } on Object {
      throw const WebSearchFailure('The search request did not complete.');
    }
    if (response.statusCode != 200) {
      throw WebSearchFailure(
        'The search endpoint returned ${response.statusCode}.',
      );
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw const WebSearchFailure('The search endpoint returned bad JSON.');
    }
    return parseBraveResults(decoded, limit: limit);
  }
}

/// Extracts organic web results from Brave's JSON envelope.
///
/// Exposed for tests: the shape is the part that breaks, and it must be
/// provable without a network call.
List<WebSearchResult> parseBraveResults(Object? decoded, {int limit = 5}) {
  if (limit <= 0 || decoded is! Map) return const <WebSearchResult>[];
  final Object? web = decoded['web'];
  if (web is! Map) return const <WebSearchResult>[];
  final Object? results = web['results'];
  if (results is! List) return const <WebSearchResult>[];

  final out = <WebSearchResult>[];
  for (final Object? entry in results) {
    if (entry is! Map) continue;
    final String title = _plain(entry['title']);
    final String url = (entry['url'] as String?)?.trim() ?? '';
    if (title.isEmpty || url.isEmpty) continue;
    final Uri? parsed = Uri.tryParse(url);
    if (parsed == null || !parsed.hasScheme) continue;
    if (parsed.scheme != 'http' && parsed.scheme != 'https') continue;
    out.add(
      WebSearchResult(
        title: title,
        url: url,
        snippet: _plain(entry['description']),
      ),
    );
    if (out.length >= limit) break;
  }
  return out;
}

final RegExp _tagPattern = RegExp(r'<[^>]+>');
final RegExp _spacePattern = RegExp(r'\s+');

String _plain(Object? value) {
  if (value is! String || value.isEmpty) return '';
  final String withoutTags = value.replaceAll(_tagPattern, ' ');
  return _decodeEntities(withoutTags).replaceAll(_spacePattern, ' ').trim();
}

String _decodeEntities(String value) {
  var decoded = value
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAll('&nbsp;', ' ');
  decoded = decoded.replaceAllMapped(RegExp(r'&#(x?)([0-9a-fA-F]+);'), (
    Match match,
  ) {
    final int? code = int.tryParse(
      match.group(2)!,
      radix: match.group(1)!.isEmpty ? 10 : 16,
    );
    return code == null ? match.group(0)! : String.fromCharCode(code);
  });
  return decoded;
}

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../domain/ports/web_search_port.dart';

/// Exa Search API client.
///
/// Exa is a keyed neural search API: the app cannot scrape a results page, and
/// keyless engines challenged or served unrelated cached results when tested
/// repeatedly. The key is stored like the model key (secure storage) and stays
/// optional: without it the globe explains how to enable search.
final class ExaSearchAdapter implements WebSearchPort {
  ExaSearchAdapter({
    required this.apiKey,
    http.Client? client,
    this.timeout = _timeout,
  }) : _client = client ?? http.Client();

  static const Duration _timeout = Duration(seconds: 15);
  static const String endpoint = 'https://api.exa.ai/search';

  /// How much page text Exa returns per result; enough for the model to judge
  /// relevance without paying for whole pages.
  static const int maxCharacters = 600;

  final String apiKey;
  final http.Client _client;
  final Duration timeout;

  @override
  Future<List<WebSearchResult>> search(String query, {int limit = 5}) async {
    final String trimmed = query.trim();
    if (trimmed.isEmpty || apiKey.trim().isEmpty) {
      return const <WebSearchResult>[];
    }
    final String body = jsonEncode(<String, Object?>{
      'query': trimmed,
      'numResults': limit.clamp(1, 20),
      'type': 'auto',
      'contents': <String, Object?>{
        'text': <String, Object?>{'maxCharacters': maxCharacters},
      },
    });

    final http.Response response;
    try {
      response = await _client
          .post(
            Uri.parse(endpoint),
            headers: <String, String>{
              'Accept': 'application/json',
              'Content-Type': 'application/json',
              'x-api-key': apiKey.trim(),
            },
            body: body,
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
    return parseExaResults(decoded, limit: limit);
  }
}

/// Extracts organic results from Exa's JSON envelope.
///
/// Exposed for tests: the shape is the part that breaks, and it must be
/// provable without a network call.
List<WebSearchResult> parseExaResults(Object? decoded, {int limit = 5}) {
  if (limit <= 0 || decoded is! Map) return const <WebSearchResult>[];
  final Object? results = decoded['results'];
  if (results is! List) return const <WebSearchResult>[];

  final out = <WebSearchResult>[];
  for (final Object? entry in results) {
    if (entry is! Map) continue;
    final String title = (entry['title'] as String?)?.trim() ?? '';
    final String url = (entry['url'] as String?)?.trim() ?? '';
    if (title.isEmpty || url.isEmpty) continue;
    final Uri? parsed = Uri.tryParse(url);
    if (parsed == null || !parsed.hasScheme) continue;
    if (parsed.scheme != 'http' && parsed.scheme != 'https') continue;
    out.add(
      WebSearchResult(title: title, url: url, snippet: _snippet(entry['text'])),
    );
    if (out.length >= limit) break;
  }
  return out;
}

final RegExp _spacePattern = RegExp(r'\s+');

String _snippet(Object? value) {
  if (value is! String) return '';
  final String plain =
      value
          .replaceAllMapped(
            RegExp(r'!?\[([^\]]*)\]\([^)]*\)'),
            (Match match) => match.group(1) ?? '',
          )
          .replaceAll(RegExp(r'[#*_>`]+'), ' ')
          .replaceAll(_spacePattern, ' ')
          .trim();
  if (plain.length <= 400) return plain;
  return '${plain.substring(0, 400)}…';
}

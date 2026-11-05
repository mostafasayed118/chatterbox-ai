import 'dart:async';

import 'package:http/http.dart' as http;

import '../../domain/ports/web_search_port.dart';

/// Reads DuckDuckGo's no-JavaScript results page.
///
/// No API key is required, which keeps the app BYOK for the model only. The
/// endpoint is HTML, so parsing is deliberately tolerant: a layout change
/// degrades to fewer results (or none) instead of crashing the send path.
final class DuckDuckGoSearchAdapter implements WebSearchPort {
  DuckDuckGoSearchAdapter({http.Client? client, this.timeout = _timeout})
    : _client = client ?? http.Client();

  static const Duration _timeout = Duration(seconds: 10);

  /// A browser user agent: the endpoint serves an empty page to clients that
  /// look scripted.
  static const String _userAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36';

  final http.Client _client;
  final Duration timeout;

  @override
  Future<List<WebSearchResult>> search(String query, {int limit = 5}) async {
    final String trimmed = query.trim();
    if (trimmed.isEmpty) return const <WebSearchResult>[];
    final Uri uri = Uri.https('html.duckduckgo.com', '/html/', <String, String>{
      'q': trimmed,
    });

    final http.Response response;
    try {
      response = await _client
          .get(
            uri,
            headers: const <String, String>{
              'User-Agent': _userAgent,
              'Accept': 'text/html,application/xhtml+xml',
              'Accept-Language': 'en-US,en;q=0.9,ar;q=0.8',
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
    return parseDuckDuckGoHtml(response.body, limit: limit);
  }
}

/// Extracts organic results from a DuckDuckGo HTML page.
///
/// Exposed for tests: the parser is the part that breaks when the page
/// changes, and it must be provable without a network call.
List<WebSearchResult> parseDuckDuckGoHtml(String html, {int limit = 5}) {
  if (limit <= 0) return const <WebSearchResult>[];

  final List<({String url, String title})> links =
      <({String url, String title})>[];
  for (final RegExpMatch match in _anchorPattern.allMatches(html)) {
    final String attributes = match.group(1) ?? '';
    if (!attributes.contains('result__a')) continue;
    // Sponsored blocks carry the same link class; they are not organic.
    if (attributes.contains('result--ad')) continue;
    final String? href = _attribute(attributes, 'href');
    if (href == null) continue;
    final String? url = _targetUrl(href);
    if (url == null) continue;
    final String title = _text(match.group(2) ?? '');
    if (title.isEmpty) continue;
    links.add((url: url, title: title));
    if (links.length >= limit) break;
  }
  if (links.isEmpty) return const <WebSearchResult>[];

  final List<String> snippets = <String>[
    for (final RegExpMatch match in _snippetPattern.allMatches(html))
      _text(match.group(3) ?? ''),
  ];

  return <WebSearchResult>[
    for (var i = 0; i < links.length; i++)
      WebSearchResult(
        title: links[i].title,
        url: links[i].url,
        snippet: i < snippets.length ? snippets[i] : '',
      ),
  ];
}

final RegExp _anchorPattern = RegExp(
  r'<a\b([^>]*)>(.*?)</a>',
  dotAll: true,
  caseSensitive: false,
);

final RegExp _snippetPattern = RegExp(
  r'<(a|div)\b([^>]*result__snippet[^>]*)>(.*?)</\1>',
  dotAll: true,
  caseSensitive: false,
);

final RegExp _tagPattern = RegExp(r'<[^>]+>');
final RegExp _spacePattern = RegExp(r'\s+');

String? _attribute(String attributes, String name) {
  final RegExpMatch? match = RegExp(
    '$name\\s*=\\s*"([^"]*)"',
    caseSensitive: false,
  ).firstMatch(attributes);
  return match?.group(1);
}

/// DDG wraps every organic link in a redirect whose `uddg` parameter is the
/// real destination.
String? _targetUrl(String href) {
  final String decodedHref = _decodeEntities(href);
  final Uri? redirect = Uri.tryParse(
    decodedHref.startsWith('//') ? 'https:$decodedHref' : decodedHref,
  );
  final String? target = redirect?.queryParameters['uddg'];
  final Uri? uri = Uri.tryParse(target ?? decodedHref);
  if (uri == null || !uri.hasScheme) return null;
  if (uri.scheme != 'http' && uri.scheme != 'https') return null;
  if (uri.host.isEmpty) return null;
  return uri.toString();
}

String _text(String html) {
  final String plain = html.replaceAll(_tagPattern, ' ');
  return _decodeEntities(plain).replaceAll(_spacePattern, ' ').trim();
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

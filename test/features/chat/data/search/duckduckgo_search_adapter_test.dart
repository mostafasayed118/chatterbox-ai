import 'package:chat_ai_app/features/chat/data/search/duckduckgo_search_adapter.dart';
import 'package:chat_ai_app/features/chat/domain/ports/web_search_port.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const String _fixture = '''
<html><body>
<div class="result results_links">
  <a rel="nofollow" class="result__a" href="//duckduckgo.com/l/?uddg=https%3A%2F%2Fflutter.dev%2Fdocs&amp;rut=abc">Flutter &amp; Dart</a>
  <a class="result__snippet" href="//duckduckgo.com/l/?uddg=https%3A%2F%2Fflutter.dev%2Fdocs">Build <b>apps</b> for any screen.</a>
</div>
<div class="result results_links result--ad">
  <a rel="nofollow" class="result__a result--ad" href="//duckduckgo.com/y.js?ad=1">Sponsored</a>
</div>
<div class="result results_links">
  <a rel="nofollow" class="result__a" href="//duckduckgo.com/l/?uddg=https%3A%2F%2Fpub.dev%2Fpackages%2Fhttp&amp;rut=def">http package &#39;pub&#39;</a>
  <a class="result__snippet">A composable HTTP client.</a>
</div>
</body></html>
''';

void main() {
  test('parses organic results, decodes entities and skips ads', () {
    final results = parseDuckDuckGoHtml(_fixture);

    expect(results, hasLength(2));
    expect(results.first.title, 'Flutter & Dart');
    expect(results.first.url, 'https://flutter.dev/docs');
    expect(results.first.snippet, 'Build apps for any screen.');
    expect(results.last.title, "http package 'pub'");
    expect(results.last.url, 'https://pub.dev/packages/http');
  });

  test('honours the limit and an empty page is not an error', () {
    expect(parseDuckDuckGoHtml(_fixture, limit: 1), hasLength(1));
    expect(
      parseDuckDuckGoHtml('<html><body>No results</body></html>'),
      isEmpty,
    );
    expect(parseDuckDuckGoHtml(_fixture, limit: 0), isEmpty);
  });

  test(
    'requests the HTML endpoint with the query and a browser agent',
    () async {
      late Uri requested;
      late Map<String, String> headers;
      final adapter = DuckDuckGoSearchAdapter(
        client: MockClient((http.Request request) async {
          requested = request.url;
          headers = request.headers;
          return http.Response(_fixture, 200);
        }),
      );

      final results = await adapter.search('flutter  docs');

      expect(results, hasLength(2));
      expect(requested.host, 'html.duckduckgo.com');
      expect(requested.queryParameters['q'], 'flutter  docs');
      expect(headers['User-Agent'], contains('Mozilla/5.0'));
    },
  );

  test('a non-200 answer is a typed failure', () async {
    final adapter = DuckDuckGoSearchAdapter(
      client: MockClient((_) async => http.Response('busy', 503)),
    );

    await expectLater(
      adapter.search('anything'),
      throwsA(isA<WebSearchFailure>()),
    );
  });

  test('an empty query never hits the network', () async {
    var calls = 0;
    final adapter = DuckDuckGoSearchAdapter(
      client: MockClient((_) async {
        calls++;
        return http.Response(_fixture, 200);
      }),
    );

    expect(await adapter.search('   '), isEmpty);
    expect(calls, 0);
  });
}

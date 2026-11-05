import 'dart:convert';

import 'package:chat_ai_app/features/chat/data/search/exa_search_adapter.dart';
import 'package:chat_ai_app/features/chat/domain/ports/web_search_port.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const String _fixture = '''
{
  "results": [
    {
      "title": "Spain crowned World Cup champions",
      "url": "https://www.fifa.com/en/tournaments/mens/worldcup/canadamexicousa2026/news/spain",
      "text": "# Spain crowned\\n\\n[Spain](https://fifa.com) beat **Argentina** 1-0."
    },
    {
      "title": "Entry without a url",
      "text": "This one is skipped."
    },
    {
      "title": "Entry with a bad scheme",
      "url": "ftp://example.com/file",
      "text": "This one is skipped too."
    },
    {
      "title": "Second result",
      "url": "https://example.com/second",
      "text": "Plain page text."
    }
  ]
}
''';

void main() {
  test('parses Exa results and strips markdown noise', () {
    final results = parseExaResults(jsonDecode(_fixture));

    expect(results, hasLength(2));
    expect(results.first.title, 'Spain crowned World Cup champions');
    expect(
      results.first.url,
      'https://www.fifa.com/en/tournaments/mens/worldcup/canadamexicousa2026/news/spain',
    );
    expect(results.first.snippet, 'Spain crowned Spain beat Argentina 1-0.');
    expect(results.last.title, 'Second result');
  });

  test('honours the limit and tolerates an empty envelope', () {
    expect(parseExaResults(jsonDecode(_fixture), limit: 1), hasLength(1));
    expect(parseExaResults(const <String, Object?>{}), isEmpty);
    expect(parseExaResults(null), isEmpty);
    expect(parseExaResults(jsonDecode('{"results":[]}')), isEmpty);
  });

  test('caps a long snippet', () {
    final results = parseExaResults(<String, Object?>{
      'results': <Object?>[
        <String, Object?>{
          'title': 'Long',
          'url': 'https://example.com/long',
          'text': 'x' * 900,
        },
      ],
    });

    expect(results.single.snippet.length, 401);
    expect(results.single.snippet.endsWith('…'), isTrue);
  });

  test('posts the key and the query to the Exa endpoint', () async {
    late http.Request captured;
    final adapter = ExaSearchAdapter(
      apiKey: 'test-key',
      client: MockClient((http.Request request) async {
        captured = request;
        return http.Response(_fixture, 200);
      }),
    );

    final results = await adapter.search('flutter docs');

    expect(results, hasLength(2));
    expect(captured.method, 'POST');
    expect(captured.url.host, 'api.exa.ai');
    expect(captured.url.path, '/search');
    expect(captured.headers['x-api-key'], 'test-key');

    final body = jsonDecode(captured.body) as Map<String, Object?>;
    expect(body['query'], 'flutter docs');
    expect(body['numResults'], 5);
    expect(body['contents'], isA<Map<String, Object?>>());
  });

  test('a non-200 answer is a typed failure', () async {
    final adapter = ExaSearchAdapter(
      apiKey: 'test-key',
      client: MockClient((_) async => http.Response('unauthorized', 401)),
    );

    await expectLater(
      adapter.search('anything'),
      throwsA(isA<WebSearchFailure>()),
    );
  });

  test('an empty key never hits the network', () async {
    var calls = 0;
    final adapter = ExaSearchAdapter(
      apiKey: '  ',
      client: MockClient((_) async {
        calls++;
        return http.Response(_fixture, 200);
      }),
    );

    expect(await adapter.search('anything'), isEmpty);
    expect(calls, 0);
  });
}

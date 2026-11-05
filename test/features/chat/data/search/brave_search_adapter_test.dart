import 'dart:convert';

import 'package:chat_ai_app/features/chat/data/search/brave_search_adapter.dart';
import 'package:chat_ai_app/features/chat/domain/ports/web_search_port.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const String _fixture = '''
{
  "web": {
    "results": [
      {
        "title": "Flutter <b>docs</b>",
        "url": "https://flutter.dev/docs",
        "description": "Build <strong>apps</strong> for any screen &amp; more."
      },
      {
        "title": "Pub",
        "url": "https://pub.dev",
        "description": "The Dart package site."
      },
      {
        "title": "",
        "url": "https://ignored.example",
        "description": "An entry with no title is skipped."
      }
    ]
  }
}
''';

void main() {
  test('parses Brave results, strips HTML and decodes entities', () {
    final results = parseBraveResults(jsonDecode(_fixture));

    expect(results, hasLength(2));
    expect(results.first.title, 'Flutter docs');
    expect(results.first.url, 'https://flutter.dev/docs');
    expect(results.first.snippet, 'Build apps for any screen & more.');
    expect(results.last.title, 'Pub');
  });

  test('honours the limit and tolerates an empty envelope', () {
    expect(parseBraveResults(jsonDecode(_fixture), limit: 1), hasLength(1));
    expect(parseBraveResults(const <String, Object?>{}), isEmpty);
    expect(parseBraveResults(null), isEmpty);
    expect(parseBraveResults(jsonDecode('{"web":{}}')), isEmpty);
  });

  test('sends the key and the query to the Brave endpoint', () async {
    late Uri requested;
    late Map<String, String> headers;
    final adapter = BraveSearchAdapter(
      apiKey: 'test-key',
      client: MockClient((http.Request request) async {
        requested = request.url;
        headers = request.headers;
        return http.Response(_fixture, 200);
      }),
    );

    final results = await adapter.search('flutter docs');

    expect(results, hasLength(2));
    expect(requested.host, 'api.search.brave.com');
    expect(requested.path, '/res/v1/web/search');
    expect(requested.queryParameters['q'], 'flutter docs');
    expect(requested.queryParameters['count'], '5');
    expect(headers['X-Subscription-Token'], 'test-key');
  });

  test('a non-200 answer is a typed failure', () async {
    final adapter = BraveSearchAdapter(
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
    final adapter = BraveSearchAdapter(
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

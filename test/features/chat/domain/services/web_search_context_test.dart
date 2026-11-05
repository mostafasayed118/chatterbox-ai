import 'package:chat_ai_app/features/chat/domain/ports/web_search_port.dart';
import 'package:chat_ai_app/features/chat/domain/services/web_search_context.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('numbers results and tells the model to cite them', () {
    final context = buildWebSearchContext('flutter', const <WebSearchResult>[
      WebSearchResult(
        title: 'Flutter',
        url: 'https://flutter.dev',
        snippet: 'Build apps.',
      ),
      WebSearchResult(title: 'Pub', url: 'https://pub.dev', snippet: ''),
    ]);

    expect(context, contains('Web search results for: flutter'));
    expect(context, contains('The user\'s question follows'));
    expect(context, contains('[1] Flutter\nhttps://flutter.dev\nBuild apps.'));
    expect(context, contains('[2] Pub\nhttps://pub.dev'));
    expect(context, contains('cite each fact'));
    expect(context.trimRight(), context, reason: 'no trailing blank line');
  });
}

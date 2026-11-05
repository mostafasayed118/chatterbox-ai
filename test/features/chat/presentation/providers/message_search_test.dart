import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/message_search.dart';
import 'package:flutter_test/flutter_test.dart';

Message _message(String text, {bool user = false}) => Message(
  text: text,
  role: user ? MessageRole.user : MessageRole.assistant,
);

void main() {
  test('finds every message containing the query, case-insensitively', () {
    final messages = <Message>[
      _message('The Nile is long', user: true),
      _message('Cairo was founded in 969'),
      _message('The nile delta is fertile'),
    ];

    final matches = searchMessages(messages, 'NILE');

    expect(matches.map((MessageMatch m) => m.index), <int>[0, 2]);
  });

  test('builds a snippet around a match in a long message', () {
    final messages = <Message>[
      _message('${'a' * 200}needle${'b' * 200}'),
    ];

    final match = searchMessages(messages, 'needle').single;

    expect(match.snippet, contains('needle'));
    expect(match.snippet.length, lessThan(160));
  });

  test('an empty or whitespace query has no matches', () {
    expect(searchMessages(<Message>[_message('hello')], ''), isEmpty);
    expect(searchMessages(<Message>[_message('hello')], '   '), isEmpty);
  });
}

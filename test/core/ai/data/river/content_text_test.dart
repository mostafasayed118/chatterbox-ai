import 'package:chat_ai_app/core/ai/data/river/content_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('passes a plain string through', () {
    expect(contentText('hello'), 'hello');
  });

  test('joins text parts from a list', () {
    expect(
      contentText(<Object?>[
        <String, Object?>{'type': 'text', 'text': 'The PDF says '},
        <String, Object?>{'type': 'text', 'text': '12345.'},
      ]),
      'The PDF says 12345.',
    );
  });

  test('keeps bare strings inside a list', () {
    expect(contentText(<Object?>['a', 'b']), 'ab');
  });

  test('decodes a stringified parts array', () {
    expect(
      contentText(
        '[{"type":"text","text":"Hello "},{"type":"text","text":"world"}]',
      ),
      'Hello world',
    );
  });

  test('keeps a plain string that merely looks bracketed', () {
    expect(contentText('[not json]'), '[not json]');
  });

  test('returns empty for null and non-text values', () {
    expect(contentText(null), '');
    expect(contentText(42), '42');
    expect(
      contentText(<Object?>[
        <String, Object?>{'type': 'image'},
      ]),
      '',
    );
  });
}

import 'package:chat_ai_app/core/ai/data/river/sse_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses one data frame', () {
    final parser = SseParser();
    final frames = parser.add('data: {"a":1}\n\n');
    expect(frames, hasLength(1));
    expect((frames.single as SseData).data, '{"a":1}');
  });

  test('parses a JSON frame split across chunks', () {
    final parser = SseParser();
    expect(parser.add('data: {"a"'), isEmpty);
    final frames = parser.add(':1}\n\n');
    expect(frames, hasLength(1));
    expect((frames.single as SseData).data, '{"a":1}');
  });

  test('joins multi-line data', () {
    final parser = SseParser();
    final frames = parser.add('data: line1\ndata: line2\n\n');
    expect((frames.single as SseData).data, 'line1\nline2');
  });

  test('keeps a comment frame', () {
    final parser = SseParser();
    final frames = parser.add(': keep-alive\n\n');
    expect((frames.single as SseComment).text, 'keep-alive');
  });

  test('recognizes the done sentinel', () {
    final parser = SseParser();
    final frames = parser.add('data: [DONE]\n\n');
    expect(frames.single, isA<SseDone>());
  });

  test('flushes a partial frame on close', () {
    final parser = SseParser();
    expect(parser.add('data: {"a":1}'), isEmpty);
    final frames = parser.close();
    expect((frames.single as SseData).data, '{"a":1}');
  });

  test('rejects an oversized frame buffer', () {
    final parser = SseParser(maxBufferChars: 8);
    expect(() => parser.add('data: 123456789'), throwsFormatException);
  });
}

import 'package:chat_ai_app/core/utils/debug_log.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('debugLog', () {
    test('accepts a message alone', () {
      expect(() => debugLog('unit test message'), returnsNormally);
    });

    test('accepts an error and a stack trace', () {
      expect(
        () => debugLog(
          'unit test failure',
          StateError('boom'),
          StackTrace.current,
        ),
        returnsNormally,
      );
    });

    test('accepts a non-Error diagnostic object', () {
      expect(
        () => debugLog('unit test diagnostic', 'raw detail'),
        returnsNormally,
      );
    });
  });
}

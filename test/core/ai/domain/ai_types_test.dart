import 'dart:typed_data';

import 'package:chat_ai_app/core/ai/domain/ai_error.dart';
import 'package:chat_ai_app/core/ai/domain/ai_types.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a message carries text and image parts', () {
    final message = AiMessage(
      role: AiRole.user,
      parts: <AiPart>[
        const TextPart('describe this'),
        ImagePart(bytes: Uint8List.fromList(<int>[1, 2, 3]), mime: 'image/png'),
      ],
    );

    expect(message.role, AiRole.user);
    expect(message.plainText, 'describe this');
    expect(message.parts.whereType<ImagePart>().single.mime, 'image/png');
  });

  test('a request streams by default', () {
    const request = AiRequest(modelId: 'model', messages: <AiMessage>[]);
    expect(request.stream, isTrue);
    expect(request.options.maxTokens, isNull);
  });

  test('an error prints a redacted message', () {
    const error = AiError(
      AiErrorKind.unauthorized,
      message: 'bad token rv_live_secret and Bearer abc123',
    );
    expect(error.toString(), contains('unauthorized'));
    expect(error.toString(), isNot(contains('rv_live_secret')));
    expect(error.toString(), isNot(contains('abc123')));
  });

  test('a failure event carries the typed kind', () {
    const failure = AiFailure(AiError(AiErrorKind.outOfCredits));
    expect(failure.error.kind, AiErrorKind.outOfCredits);
    expect(failure.toString(), contains('outOfCredits'));
  });
}

import 'package:chat_ai_app/core/ai/data/river/http_error_mapper.dart';
import 'package:chat_ai_app/core/ai/domain/ai_service.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/domain/services/chat_history_window.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the old HTTP mapper keeps its pre-rewrite classifications', () {
    expect(
      HttpErrorMapper.errorForStatus(401, '').type,
      AiErrorType.unauthorized,
    );
    expect(
      HttpErrorMapper.errorForStatus(402, '').type,
      AiErrorType.invalidRequest,
    );
    expect(
      HttpErrorMapper.errorForStatus(429, '').type,
      AiErrorType.rateLimited,
    );
    expect(HttpErrorMapper.errorForStatus(500, '').type, AiErrorType.server);
  });

  test('the old history window caps at 40 turns and keeps the newest', () {
    final messages = <Message>[
      for (var i = 0; i < 60; i++)
        Message(
          text: 'message $i ${'x' * 100}',
          role: i.isEven ? MessageRole.user : MessageRole.assistant,
        ),
    ];

    final turns = ChatHistoryWindow.build(messages, systemPrompt: 'system');

    expect(turns.first.role, 'system');
    expect(turns.length, 41);
    expect(turns.last.content, messages.last.text);
  });
}

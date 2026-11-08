import 'dart:typed_data';

import 'package:chat_ai_app/core/ai/domain/ai_types.dart';
import 'package:chat_ai_app/core/ai/domain/context_budget.dart';
import 'package:flutter_test/flutter_test.dart';

AiMessage _text(AiRole role, String text) =>
    AiMessage(role: role, parts: <AiPart>[TextPart(text)]);

List<AiMessage> _alternating(int count, {int chars = 100}) => <AiMessage>[
  for (var i = 0; i < count; i++)
    _text(i.isEven ? AiRole.user : AiRole.assistant, 'm$i ${'x' * chars}'),
];

void main() {
  test('auto drops the oldest messages and keeps the newest', () {
    final messages = _alternating(60);
    final plan = planContext(
      messages: messages,
      policy: ContextPolicy.auto,
      budgetTokens: 1000,
    );

    expect(plan.droppedCount, greaterThan(0));
    expect(plan.messages.last, messages.last);
    expect(plan.messages.length, lessThan(messages.length));
    expect(plan.estimatedTokens, lessThanOrEqualTo(1100));
  });

  test('a single oversized newest message is kept intact', () {
    final messages = <AiMessage>[_text(AiRole.user, 'x' * 50000)];
    final plan = planContext(
      messages: messages,
      policy: ContextPolicy.auto,
      budgetTokens: 1000,
    );

    expect(plan.messages, hasLength(1));
    expect(plan.messages.single, messages.single);
    expect(plan.newestExceedsBudget, isTrue);
  });

  test('the system prompt is always first', () {
    final messages = <AiMessage>[
      _text(AiRole.system, 'be helpful'),
      ..._alternating(3),
    ];
    final plan = planContext(
      messages: messages,
      policy: ContextPolicy.auto,
      budgetTokens: 1000,
    );

    expect(plan.messages.first.role, AiRole.system);
    expect(plan.messages.first.plainText, 'be helpful');
  });

  test('the full policy returns every message', () {
    final messages = _alternating(60);
    final plan = planContext(
      messages: messages,
      policy: ContextPolicy.full,
      budgetTokens: 1,
    );

    expect(plan.messages, hasLength(60));
    expect(plan.droppedCount, 0);
    expect(plan.newestExceedsBudget, isFalse);
  });

  test('an image part adds a thousand tokens', () {
    final imageMessage = AiMessage(
      role: AiRole.user,
      parts: <AiPart>[
        ImagePart(bytes: Uint8List.fromList(<int>[1, 2, 3]), mime: 'image/png'),
      ],
    );

    expect(
      estimateTokens(<AiMessage>[imageMessage]),
      greaterThanOrEqualTo(1000),
    );
  });
}

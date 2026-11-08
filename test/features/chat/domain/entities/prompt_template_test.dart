import 'package:chat_ai_app/features/chat/domain/entities/prompt_template.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('round-trips prompts and skips corrupt entries', () {
    final prompts = <PromptTemplate>[
      const PromptTemplate(id: 'p1', title: 'Summarise', body: 'Summarise:'),
    ];

    final decoded = promptsFromJson(promptsToJson(prompts));

    expect(decoded, hasLength(1));
    expect(decoded.single.id, 'p1');
    expect(decoded.single.title, 'Summarise');
    expect(decoded.single.body, 'Summarise:');

    expect(promptsFromJson('not json'), isEmpty);
    expect(promptsFromJson('[{"id":"x"}]'), isEmpty);
    expect(promptsFromJson('[]'), isEmpty);
  });

  test('new prompts are kept newest-first', () {
    final prompts = upsertPrompt(
      const <PromptTemplate>[],
      const PromptTemplate(id: 'a', title: 'A', body: 'first'),
    );
    final next = upsertPrompt(
      prompts,
      const PromptTemplate(id: 'b', title: 'B', body: 'second'),
    );

    expect(next.map((PromptTemplate p) => p.id), <String>['b', 'a']);
  });

  test('upsert replaces an existing prompt in place', () {
    final prompts = <PromptTemplate>[
      const PromptTemplate(id: 'a', title: 'A', body: 'old'),
      const PromptTemplate(id: 'b', title: 'B', body: 'keep'),
    ];

    final next = upsertPrompt(
      prompts,
      const PromptTemplate(id: 'a', title: 'A2', body: 'new'),
    );

    expect(next.map((PromptTemplate p) => p.title), <String>['A2', 'B']);
  });
}

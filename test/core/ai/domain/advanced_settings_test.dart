import 'package:chat_ai_app/core/ai/domain/advanced_settings.dart';
import 'package:chat_ai_app/core/ai/domain/context_budget.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the defaults match the spec', () {
    const settings = AdvancedSettings.defaults;
    expect(settings.contextPolicy, ContextPolicy.auto);
    expect(settings.contextBudgetTokens, 100000);
    expect(settings.maxTokens, 4096);
    expect(settings.temperature, isNull);
    expect(settings.topP, isNull);
    expect(settings.seed, isNull);
    expect(settings.stop, isEmpty);
    expect(settings.requestTimeoutSeconds, 300);
    expect(settings.retryAttempts, 3);
    expect(settings.maxInputChars, 1000000);
    expect(settings.systemPromptMaxChars, 200000);
    expect(settings.showTrimNotice, isTrue);
  });

  test('json round-trips every field', () {
    const settings = AdvancedSettings(
      contextPolicy: ContextPolicy.custom,
      contextBudgetTokens: 50000,
      maxTokens: 8192,
      temperature: 0.7,
      topP: 0.9,
      seed: 42,
      stop: <String>['END'],
      requestTimeoutSeconds: 600,
      retryAttempts: 5,
      maxInputChars: 250000,
      systemPromptMaxChars: 50000,
      showTrimNotice: false,
    );

    final restored = AdvancedSettings.fromJson(settings.toJson());

    expect(restored.contextPolicy, ContextPolicy.custom);
    expect(restored.contextBudgetTokens, 50000);
    expect(restored.maxTokens, 8192);
    expect(restored.temperature, 0.7);
    expect(restored.topP, 0.9);
    expect(restored.seed, 42);
    expect(restored.stop, <String>['END']);
    expect(restored.requestTimeoutSeconds, 600);
    expect(restored.retryAttempts, 5);
    expect(restored.maxInputChars, 250000);
    expect(restored.systemPromptMaxChars, 50000);
    expect(restored.showTrimNotice, isFalse);
  });

  test('validated clamps every boundary', () {
    const extreme = AdvancedSettings(
      contextBudgetTokens: 1,
      maxTokens: 999999,
      temperature: 5,
      topP: -1,
      seed: -4,
      stop: <String>[' a ', '', 'b', 'c', 'd', 'e'],
      requestTimeoutSeconds: 10,
      retryAttempts: 99,
      maxInputChars: 100,
      systemPromptMaxChars: 100,
    );

    final fixed = extreme.validated();

    expect(fixed.contextBudgetTokens, 4000);
    expect(fixed.maxTokens, 131072);
    expect(fixed.temperature, 2);
    expect(fixed.topP, 0);
    expect(fixed.seed, -4);
    expect(fixed.stop, <String>['a', 'b', 'c', 'd']);
    expect(fixed.requestTimeoutSeconds, 30);
    expect(fixed.retryAttempts, 5);
    expect(fixed.maxInputChars, 8000);
    expect(fixed.systemPromptMaxChars, 4000);
  });

  test('zero timeout means no timeout and is kept', () {
    expect(
      const AdvancedSettings(
        requestTimeoutSeconds: 0,
      ).validated().requestTimeoutSeconds,
      0,
    );
  });

  test('wrong-typed json falls back per field', () {
    final restored = AdvancedSettings.fromJson(<String, Object?>{
      'contextBudgetTokens': 'large',
      'maxTokens': 2048.5,
      'temperature': 'hot',
      'retryAttempts': true,
      'stop': 'END',
      'showTrimNotice': 'yes',
    });

    expect(restored.contextBudgetTokens, 100000);
    expect(restored.maxTokens, 4096);
    expect(restored.temperature, isNull);
    expect(restored.retryAttempts, 3);
    expect(restored.stop, isEmpty);
    expect(restored.showTrimNotice, isTrue);
  });
}

import 'package:chat_ai_app/features/chat/presentation/providers/usage_meter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('formats token counts compactly', () {
    expect(formatTokenCount(999), '999');
    expect(formatTokenCount(1000), '1.0K');
    expect(formatTokenCount(12345), '12.3K');
    expect(formatTokenCount(1200000), '1.2M');
  });

  test('describes the last request against the budget', () {
    final text = usageSummary(
      promptTokens: 12345,
      completionTokens: 845,
      budgetTokens: 100000,
    );

    expect(text, '12.3K / 100.0K · 845');
  });

  test(
    'falls back to the reply count when the provider gave no prompt count',
    () {
      expect(
        usageSummary(
          promptTokens: null,
          completionTokens: 42,
          budgetTokens: 100000,
        ),
        '42',
      );
    },
  );
}

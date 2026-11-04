import 'package:chat_ai_app/app/di/core_flags.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('all flags default to false', () {
    const flags = CoreFlags();
    expect(flags.useNewAiCore, isFalse);
    expect(flags.useNewStorage, isFalse);
    expect(flags.useNewInputs, isFalse);
    expect(flags.useAdvancedSettings, isFalse);
  });

  test('explicit flags are preserved', () {
    const flags = CoreFlags(useNewAiCore: true, useNewStorage: true);
    expect(flags.useNewAiCore, isTrue);
    expect(flags.useNewStorage, isTrue);
  });
}

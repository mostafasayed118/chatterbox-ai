import 'package:chat_ai_app/core/ai/domain/ai_model.dart';
import 'package:chat_ai_app/core/ai/domain/model_catalog.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('known models carry capabilities', () {
    final model = AiModel.fromId('deepseek-ai/DeepSeek-V4.1-Flash');
    expect(model.supportsReasoning, isTrue);
    expect(model.capabilitiesKnown, isTrue);
  });

  test('an unknown model is text-only', () {
    final model = AiModel.fromId('vendor/new-model');
    expect(model.capabilitiesKnown, isFalse);
    expect(model.supportsVision, isFalse);
    expect(model.supportsReasoning, isFalse);
  });

  test('the catalog merges known capabilities onto a raw model', () {
    const raw = AiModel(
      id: 'nvidia/NVIDIA-Nemotron-3.5-Super-VL-120B-A12B-NVFP4',
    );
    final merged = ModelCatalog.merge(raw);
    expect(merged.id, raw.id);
    expect(merged.supportsVision, isTrue);
    expect(merged.capabilitiesKnown, isTrue);
  });

  test('the preferred vision model wins when it supports vision', () {
    const vision = AiModel(
      id: 'vision',
      supportsVision: true,
      capabilitiesKnown: true,
    );
    const other = AiModel(
      id: 'other',
      supportsVision: true,
      capabilitiesKnown: true,
    );
    final picked = ModelCatalog.pickVisionFallback(<AiModel>[
      other,
      vision,
    ], preferredId: 'vision');
    expect(picked?.id, 'vision');
  });

  test('the first vision model is the fallback, or null', () {
    const text = AiModel(id: 'text');
    const vision = AiModel(
      id: 'vision',
      supportsVision: true,
      capabilitiesKnown: true,
    );
    expect(
      ModelCatalog.pickVisionFallback(<AiModel>[text, vision])?.id,
      'vision',
    );
    expect(ModelCatalog.pickVisionFallback(<AiModel>[text]), isNull);
  });

  test('pickFirst prefers an explicit id, then the first model', () {
    const a = AiModel(id: 'a');
    const b = AiModel(id: 'b');
    expect(ModelCatalog.pickFirst(<AiModel>[a, b], preferredId: 'b')?.id, 'b');
    expect(ModelCatalog.pickFirst(<AiModel>[a, b])?.id, 'a');
    expect(ModelCatalog.pickFirst(const <AiModel>[]), isNull);
  });
}

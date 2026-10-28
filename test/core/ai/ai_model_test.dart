import 'package:chat_ai_app/core/ai/domain/ai_model.dart';
import 'package:flutter_test/flutter_test.dart';

const String _nemotronId =
    'nvidia/NVIDIA-Nemotron-3.5-Super-VL-120B-A12B-NVFP4';

void main() {
  group('AiModel.fromId', () {
    test('applies the known display name for every River model', () {
      expect(
        AiModel.fromId('deepseek-ai/DeepSeek-V4.1-Flash').displayName,
        'DeepSeek V4.1 Flash',
      );
      expect(
        AiModel.fromId('deepseek-ai/DeepSeek-V4.1-Flash-1017').displayName,
        'DeepSeek V4.1 Flash (1017)',
      );
      expect(
        AiModel.fromId('zai-org/GLM-5.3-Flash').displayName,
        'GLM 5.3 Flash',
      );
      expect(AiModel.fromId(_nemotronId).displayName, 'Nemotron 3.5 Super VL');
    });

    test('keeps the provider id untouched', () {
      expect(
        AiModel.fromId('zai-org/GLM-5.3-Flash').id,
        'zai-org/GLM-5.3-Flash',
      );
      expect(AiModel.fromId(_nemotronId).id, _nemotronId);
    });

    test('marks the DeepSeek and GLM models as reasoning capable', () {
      expect(
        AiModel.fromId('deepseek-ai/DeepSeek-V4.1-Flash').supportsReasoning,
        isTrue,
      );
      expect(
        AiModel.fromId(
          'deepseek-ai/DeepSeek-V4.1-Flash-1017',
        ).supportsReasoning,
        isTrue,
      );
      expect(AiModel.fromId('zai-org/GLM-5.3-Flash').supportsReasoning, isTrue);
    });

    test('marks the Nemotron model as vision capable', () {
      expect(AiModel.fromId(_nemotronId).supportsVision, isTrue);
      expect(
        AiModel.fromId(_nemotronId).supportsReasoning,
        isFalse,
        reason: 'Nemotron is a vision model, not a reasoning model',
      );
    });

    test('does not claim vision support for the DeepSeek or GLM models', () {
      expect(
        AiModel.fromId('deepseek-ai/DeepSeek-V4.1-Flash').supportsVision,
        isFalse,
      );
      expect(AiModel.fromId('zai-org/GLM-5.3-Flash').supportsVision, isFalse);
    });

    test('falls back to the raw id for an unknown model', () {
      final AiModel model = AiModel.fromId('some-vendor/Brand-New-Model');

      expect(model.id, 'some-vendor/Brand-New-Model');
      expect(model.displayName, isNull);
      expect(model.label, 'some-vendor/Brand-New-Model');
      expect(model.supportsReasoning, isFalse);
      expect(model.supportsVision, isFalse);
    });

    test('an unknown model still resolves a usable label', () {
      expect(
        AiModel.fromId('some-vendor/Brand-New-Model').label,
        isNotEmpty,
        reason:
            'a newly published River model must show up without a code change',
      );
    });
  });

  group('AiModel.label', () {
    test('returns the display name when one is set', () {
      expect(
        const AiModel(id: 'a/b', displayName: 'Friendly').label,
        'Friendly',
      );
    });

    test('falls back to the id when the display name is null', () {
      expect(const AiModel(id: 'a/b').label, 'a/b');
    });
  });

  group('AiModel equality', () {
    test('two models with the same id are equal', () {
      expect(const AiModel(id: 'a/b'), const AiModel(id: 'a/b'));
    });

    test('equality ignores the display name and the capability flags', () {
      expect(
        const AiModel(id: 'a/b', displayName: 'Friendly', supportsVision: true),
        const AiModel(id: 'a/b'),
      );
    });

    test('models with different ids are not equal', () {
      expect(const AiModel(id: 'a/b'), isNot(const AiModel(id: 'a/c')));
    });

    test('equal models share the same hash code', () {
      expect(
        const AiModel(id: 'a/b').hashCode,
        const AiModel(id: 'a/b', displayName: 'Other').hashCode,
      );
    });

    test('is not equal to an unrelated object', () {
      expect(const AiModel(id: 'a/b'), isNot(equals('a/b')));
    });
  });

  group('AiModel.defaultId', () {
    test('points at DeepSeek V4.1 Flash', () {
      expect(AiModel.defaultId, 'deepseek-ai/DeepSeek-V4.1-Flash');
    });

    test('resolves to a model with known metadata', () {
      final AiModel model = AiModel.fromId(AiModel.defaultId);

      expect(model.displayName, 'DeepSeek V4.1 Flash');
      expect(model.supportsReasoning, isTrue);
    });
  });
}

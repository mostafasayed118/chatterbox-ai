import 'package:chat_ai_app/core/ai/domain/api_config.dart';
import 'package:chat_ai_app/core/ai/domain/base_url.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ApiConfig.hasApiKey', () {
    test('is false for an empty key', () {
      expect(
        const ApiConfig(
          baseUrl: 'https://api.river.ai/v1',
          apiKey: '',
        ).hasApiKey,
        isFalse,
      );
    });

    test('is false for a whitespace-only key', () {
      expect(
        const ApiConfig(
          baseUrl: 'https://api.river.ai/v1',
          apiKey: '   ',
        ).hasApiKey,
        isFalse,
      );
    });

    test('is false for a tab and newline-only key', () {
      expect(
        const ApiConfig(
          baseUrl: 'https://api.river.ai/v1',
          apiKey: '\t\n ',
        ).hasApiKey,
        isFalse,
      );
    });

    test('is true for a non-empty key', () {
      expect(
        const ApiConfig(
          baseUrl: 'https://api.river.ai/v1',
          apiKey: 'test-key',
        ).hasApiKey,
        isTrue,
      );
    });

    test('is true for a key padded with whitespace', () {
      expect(
        const ApiConfig(
          baseUrl: 'https://api.river.ai/v1',
          apiKey: '  test-key  ',
        ).hasApiKey,
        isTrue,
      );
    });
  });

  group('ApiConfig.defaultBaseUrl', () {
    test('points at the River OpenAI-compatible endpoint', () {
      expect(ApiConfig.defaultBaseUrl, 'https://api.river.ai/v1');
    });

    test('has no trailing slash', () {
      expect(ApiConfig.defaultBaseUrl.endsWith('/'), isFalse);
    });
  });

  group('ApiConfig.environmentBaseUrl', () {
    test('is the default base url when RIVER_BASE_URL is not supplied', () {
      expect(ApiConfig.environmentBaseUrl, ApiConfig.defaultBaseUrl);
    });
  });

  group('ApiConfig.resolvedEnvironmentBaseUrl', () {
    test('falls back to the default when nothing was supplied', () {
      expect(ApiConfig.resolvedEnvironmentBaseUrl, ApiConfig.defaultBaseUrl);
    });

    test('always satisfies the shared base URL policy', () {
      final BaseUrlValidation validation = validateBaseUrl(
        ApiConfig.resolvedEnvironmentBaseUrl,
      );

      expect(validation.isValid, isTrue);
      expect(
        validation.normalized,
        ApiConfig.resolvedEnvironmentBaseUrl,
        reason: 'the resolved value must already be normalized',
      );
    });
  });

  group('ApiConfig.environmentApiKey', () {
    test('is empty when RIVER_API_KEY is not supplied', () {
      expect(ApiConfig.environmentApiKey, isEmpty);
    });
  });

  group('ApiConfig', () {
    test('exposes the base url and the key it was built with', () {
      const ApiConfig config = ApiConfig(
        baseUrl: 'https://proxy.example/v1',
        apiKey: 'secret',
      );

      expect(config.baseUrl, 'https://proxy.example/v1');
      expect(config.apiKey, 'secret');
    });

    test('does not leak the api key through toString', () {
      const ApiConfig config = ApiConfig(
        baseUrl: 'https://proxy.example/v1',
        apiKey: 'super-secret-key',
      );

      expect(config.toString(), isNot(contains('super-secret-key')));
      expect(config.toString(), contains('https://proxy.example/v1'));
    });
  });
}

import 'package:chat_ai_app/app/di/app_overrides.dart';
import 'package:chat_ai_app/app/di/core_flags.dart';
import 'package:chat_ai_app/core/ai/data/river/river_engine.dart';
import 'package:chat_ai_app/core/ai/domain/advanced_settings.dart';
import 'package:chat_ai_app/core/ai/domain/ai_model.dart';
import 'package:chat_ai_app/core/ai/domain/ai_service.dart';
import 'package:chat_ai_app/core/ai/domain/api_config.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/advanced_settings_provider.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/ai_providers.dart';
import 'package:chat_ai_app/core/storage/presentation/providers/settings_repository_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_settings_repository.dart';

class _FakeAiService implements AiService {
  @override
  Future<List<AiModel>> listModels() async => const <AiModel>[];

  @override
  Future<AiReply> complete({
    required String modelId,
    required List<AiTurn> history,
    int maxTokens = AiDefaults.maxTokens,
  }) async => const AiReply(content: '');

  @override
  Stream<AiStreamEvent> stream({
    required String modelId,
    required List<AiTurn> history,
    int maxTokens = AiDefaults.maxTokens,
  }) => const Stream<AiStreamEvent>.empty();

  @override
  void dispose() {}
}

void main() {
  test('flag off keeps the old service and leaves the gateway unmapped', () {
    final container = ProviderContainer(
      overrides: <Override>[
        ...appOverrides(flags: const CoreFlags()),
        apiConfigProvider.overrideWithValue(
          const ApiConfig(baseUrl: 'https://api.test/v1', apiKey: 'k'),
        ),
        aiServiceFactoryProvider.overrideWithValue(
          (ApiConfig config) => _FakeAiService(),
        ),
      ],
    );
    addTearDown(container.dispose);

    expect(container.read(aiServiceProvider), isA<_FakeAiService>());
    expect(
      () => container.read(aiGatewayProvider),
      throwsA(isA<UnimplementedError>()),
    );
  });

  test('flag on maps the new gateway', () {
    final container = ProviderContainer(
      overrides: <Override>[
        apiConfigProvider.overrideWithValue(
          const ApiConfig(baseUrl: 'https://api.test/v1', apiKey: 'k'),
        ),
        ...appOverrides(flags: const CoreFlags(useNewAiCore: true)),
      ],
    );
    addTearDown(container.dispose);

    expect(container.read(aiGatewayProvider), isA<RiverEngine>());
  });

  test('saved network settings reach the gateway engine', () async {
    final repository = FakeSettingsRepository(<String, Object?>{
      AdvancedSettingsNotifier.storageKey:
          const AdvancedSettings(
            requestTimeoutSeconds: 600,
            retryAttempts: 5,
          ).toJson(),
    });
    final container = ProviderContainer(
      overrides: <Override>[
        apiConfigProvider.overrideWithValue(
          const ApiConfig(baseUrl: 'https://api.test/v1', apiKey: 'k'),
        ),
        settingsRepositoryProvider.overrideWithValue(repository),
        ...appOverrides(flags: const CoreFlags(useNewAiCore: true)),
      ],
    );
    addTearDown(container.dispose);

    await container.read(advancedSettingsProvider.future);
    final RiverEngine engine = container.read(aiGatewayProvider) as RiverEngine;

    expect(engine.requestTimeout, const Duration(seconds: 600));
    expect(engine.retryPolicy.maxAttempts, 5);
    expect(engine.retryPolicy.baseDelay, const Duration(seconds: 1));
    expect(engine.retryPolicy.maxDelay, const Duration(seconds: 30));
  });

  test('a zero request timeout disables the timeout', () async {
    final repository = FakeSettingsRepository(<String, Object?>{
      AdvancedSettingsNotifier.storageKey:
          const AdvancedSettings(requestTimeoutSeconds: 0).toJson(),
    });
    final container = ProviderContainer(
      overrides: <Override>[
        apiConfigProvider.overrideWithValue(
          const ApiConfig(baseUrl: 'https://api.test/v1', apiKey: 'k'),
        ),
        settingsRepositoryProvider.overrideWithValue(repository),
        ...appOverrides(flags: const CoreFlags(useNewAiCore: true)),
      ],
    );
    addTearDown(container.dispose);

    await container.read(advancedSettingsProvider.future);
    final RiverEngine engine = container.read(aiGatewayProvider) as RiverEngine;

    expect(engine.requestTimeout, Duration.zero);
  });
}

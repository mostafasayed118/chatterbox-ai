import 'package:chat_ai_app/app/di/app_overrides.dart';
import 'package:chat_ai_app/app/di/core_flags.dart';
import 'package:chat_ai_app/core/ai/data/river/river_engine.dart';
import 'package:chat_ai_app/core/ai/domain/ai_model.dart';
import 'package:chat_ai_app/core/ai/domain/ai_service.dart';
import 'package:chat_ai_app/core/ai/domain/api_config.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/ai_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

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
}

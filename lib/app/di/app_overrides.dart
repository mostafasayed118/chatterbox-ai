import 'package:chat_ai_app/core/ai/domain/api_config.dart';
import 'package:chat_ai_app/core/ai/data/river/river_ai_service.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/ai_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Stateless ports whose adapter every launch builds the same way.
///
/// The AI factory lives here because `core/ai/data` may only be imported by
/// `app/`; the rest of the app resolves the service through
/// `aiServiceProvider`.
List<Override> appOverrides() => <Override>[
  aiServiceFactoryProvider.overrideWithValue(
    (ApiConfig config) => RiverAiService(config: config),
  ),
];

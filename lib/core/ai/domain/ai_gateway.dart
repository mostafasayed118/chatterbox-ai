import 'ai_model.dart';
import 'ai_reply.dart';
import 'ai_types.dart';

/// Provider-agnostic AI backend for the app.
abstract interface class AiGateway {
  /// Lists the models the current credentials can access.
  Future<List<AiModel>> listModels();

  /// Runs a non-streaming completion.
  Future<AiReply> complete(AiRequest request);

  /// Streams a completion. The last event is [AiFinished] or [AiFailure].
  Stream<AiEvent> stream(AiRequest request);

  /// Releases any resource held by the gateway.
  void dispose();
}

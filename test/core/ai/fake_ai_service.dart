import 'package:chat_ai_app/core/ai/ai_model.dart';
import 'package:chat_ai_app/core/ai/ai_service.dart';

/// Shared call counters.
///
/// Several [FakeAiService] instances can point at the same counter so a test
/// can observe how often the backend was asked for the model list even when
/// the provider recreates the service on every configuration change.
class ServiceCallCounter {
  int listModelsCalls = 0;
  int completeCalls = 0;
}

/// In-memory [AiService] used by the provider tests.
///
/// Records how often it was called so the tests can assert on the caching
/// behaviour of the Riverpod providers without touching the network.
class FakeAiService implements AiService {
  FakeAiService({
    ServiceCallCounter? counter,
    List<AiModel> models = const <AiModel>[],
    AiReply reply = const AiReply(content: ''),
  }) : counter = counter ?? ServiceCallCounter(),
       _models = models,
       _reply = reply;

  /// The counters this service writes to.
  final ServiceCallCounter counter;

  final List<AiModel> _models;
  final AiReply _reply;

  /// How many times [listModels] was called.
  int get listModelsCalls => counter.listModelsCalls;

  /// How many times [complete] was called.
  int get completeCalls => counter.completeCalls;

  /// Whether [dispose] was called.
  bool disposed = false;

  /// The model id of the last [complete] call.
  String? lastModelId;

  /// The history of the last [complete] call.
  List<AiTurn>? lastHistory;

  /// The token budget of the last [complete] call.
  int? lastMaxTokens;

  @override
  Future<List<AiModel>> listModels() async {
    counter.listModelsCalls++;
    return List<AiModel>.unmodifiable(_models);
  }

  @override
  Future<AiReply> complete({
    required String modelId,
    required List<AiTurn> history,
    int maxTokens = 1024,
  }) async {
    counter.completeCalls++;
    lastModelId = modelId;
    lastHistory = List<AiTurn>.unmodifiable(history);
    lastMaxTokens = maxTokens;
    return _reply;
  }

  @override
  void dispose() {
    disposed = true;
  }
}

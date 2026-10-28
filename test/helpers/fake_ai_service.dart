import 'dart:async';

import 'package:chat_ai_app/core/ai/domain/ai_model.dart';
import 'package:chat_ai_app/core/ai/domain/ai_service.dart';

/// Shared call counters.
///
/// Several [FakeAiService] instances can point at the same counter so a test
/// can observe how often the backend was asked for the model list even when
/// the provider recreates the service on every configuration change.
class ServiceCallCounter {
  int listModelsCalls = 0;
  int completeCalls = 0;
}

/// One recorded [AiService.complete] call.
class AiCall {
  const AiCall({
    required this.modelId,
    required this.history,
    required this.maxTokens,
  });

  /// Model the caller asked for.
  final String modelId;

  /// Conversation turns handed to the backend, in order.
  final List<AiTurn> history;

  /// Token budget the caller allowed.
  final int maxTokens;

  @override
  String toString() =>
      'AiCall($modelId, ${history.length} turns, $maxTokens tokens)';
}

/// In-memory [AiService] for every test that needs a fake backend.
///
/// Records every call so a test can assert on the model id, the conversation
/// history and the token budget that reached the backend, and exposes optional
/// gates so a test can hold a request in flight.
class FakeAiService extends AiService {
  FakeAiService({
    ServiceCallCounter? counter,
    List<AiModel>? models,
    this.reply = const AiReply(content: defaultReplyContent),
    this.error,
    this.replyGate,
    this.modelsGate,
    this.streamChunks,
    this.streamDelay,
    this.streamController,
  }) : counter = counter ?? ServiceCallCounter(),
       models = models ?? defaultModels;

  /// Content of the default successful reply.
  static const String defaultReplyContent = 'Hello from the fake model';

  /// The models [listModels] serves unless a test overrides them.
  static final List<AiModel> defaultModels = <AiModel>[
    AiModel.fromId('deepseek-ai/DeepSeek-V4.1-Flash'),
    AiModel.fromId('zai-org/GLM-5.3-Flash'),
    AiModel.fromId('nvidia/NVIDIA-Nemotron-3.5-Super-VL-120B-A12B-NVFP4'),
  ];

  /// The same model ids as [defaultModels] but with short labels.
  ///
  /// Widget tests must use these: the Flutter test font draws every glyph as
  /// a fixed-width box, so the real display names do not fit the 170px
  /// budget of the model picker and overflow the app bar.
  static const List<AiModel> widgetModels = <AiModel>[
    AiModel(id: 'deepseek-ai/DeepSeek-V4.1-Flash', displayName: 'DeepSeek'),
    AiModel(id: 'zai-org/GLM-5.3-Flash', displayName: 'GLM'),
    AiModel(
      id: 'nvidia/NVIDIA-Nemotron-3.5-Super-VL-120B-A12B-NVFP4',
      displayName: 'Nemotron',
    ),
  ];

  /// The counters this service writes to.
  final ServiceCallCounter counter;

  /// Models returned by [listModels].
  List<AiModel> models;

  /// Reply returned by [complete].
  AiReply reply;

  /// When set, both [listModels] and [complete] fail with this exception.
  AiException? error;

  /// When set, [complete] waits for this future before it answers.
  Completer<AiReply>? replyGate;

  /// When set, [listModels] waits for this future before it answers.
  Completer<List<AiModel>>? modelsGate;

  /// When set, [stream] emits exactly these events instead of one terminal
  /// chunk built from [reply].
  List<AiStreamEvent>? streamChunks;

  /// Delay before every entry in [streamChunks], so a test can stop the
  /// request while the answer is still growing.
  Duration? streamDelay;

  /// When set, [stream] forwards this controller's events instead of using
  /// [streamChunks]. The test decides exactly when each chunk lands, and can
  /// observe whether the chat layer cancelled its subscription.
  StreamController<AiStreamEvent>? streamController;

  /// Every [complete] and [stream] call, in the order they were made.
  final List<AiCall> calls = <AiCall>[];

  /// How many times [listModels] was called.
  int get listModelsCalls => counter.listModelsCalls;

  /// How many times [complete] was called.
  int get completeCalls => counter.completeCalls;

  /// Whether [dispose] was called.
  bool disposed = false;

  /// The most recent [complete] or [stream] call, or null when there was none.
  AiCall? get lastCall => calls.isEmpty ? null : calls.last;

  /// The model id of the last call.
  String? get lastModelId => lastCall?.modelId;

  /// The history of the last call.
  List<AiTurn>? get lastHistory => lastCall?.history;

  /// The token budget of the last call.
  int? get lastMaxTokens => lastCall?.maxTokens;

  @override
  Future<List<AiModel>> listModels() async {
    counter.listModelsCalls++;
    final Completer<List<AiModel>>? gate = modelsGate;
    if (gate != null) return gate.future;
    final AiException? failure = error;
    if (failure != null) throw failure;
    return List<AiModel>.unmodifiable(models);
  }

  @override
  Future<AiReply> complete({
    required String modelId,
    required List<AiTurn> history,
    int maxTokens = 1024,
  }) async {
    counter.completeCalls++;
    calls.add(
      AiCall(
        modelId: modelId,
        history: List<AiTurn>.unmodifiable(history),
        maxTokens: maxTokens,
      ),
    );
    final Completer<AiReply>? gate = replyGate;
    if (gate != null) return gate.future;
    final AiException? failure = error;
    if (failure != null) throw failure;
    return reply;
  }

  @override
  Stream<AiStreamEvent> stream({
    required String modelId,
    required List<AiTurn> history,
    int maxTokens = 1024,
  }) {
    calls.add(
      AiCall(
        modelId: modelId,
        history: List<AiTurn>.unmodifiable(history),
        maxTokens: maxTokens,
      ),
    );
    // Pass the controller through directly so cancelling the listener is
    // visible on the controller (an async* wrapper would swallow it until the
    // next event).
    final StreamController<AiStreamEvent>? controller = streamController;
    if (controller != null) return controller.stream;
    return _streamFrom();
  }

  Stream<AiStreamEvent> _streamFrom() async* {
    final Completer<AiReply>? gate = replyGate;
    if (gate != null) {
      final AiReply gated = await gate.future;
      yield AiStreamEvent(
        contentDelta: gated.content,
        reasoningDelta: gated.reasoning ?? '',
        done: true,
        finishReason: gated.finishReason,
      );
      return;
    }
    final AiException? failure = error;
    if (failure != null) throw failure;
    final List<AiStreamEvent>? chunks = streamChunks;
    if (chunks != null) {
      for (final AiStreamEvent chunk in chunks) {
        final Duration? delay = streamDelay;
        if (delay != null) await Future<void>.delayed(delay);
        yield chunk;
      }
      return;
    }
    yield AiStreamEvent(
      contentDelta: reply.content,
      reasoningDelta: reply.reasoning ?? '',
      done: true,
      finishReason: reply.finishReason,
    );
  }

  @override
  void dispose() {
    disposed = true;
  }
}

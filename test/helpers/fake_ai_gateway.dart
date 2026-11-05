import 'dart:async';

import 'package:chat_ai_app/core/ai/domain/ai_error.dart';
import 'package:chat_ai_app/core/ai/domain/ai_gateway.dart';
import 'package:chat_ai_app/core/ai/domain/ai_model.dart';
import 'package:chat_ai_app/core/ai/domain/ai_service.dart' show AiReply;
import 'package:chat_ai_app/core/ai/domain/ai_types.dart';

/// Shared call counters for gateways created on every provider rebuild.
class GatewayCallCounter {
  int listModelsCalls = 0;
  int completeCalls = 0;
  int streamCalls = 0;
}

/// In-memory [AiGateway] for the Phase 5 test migration.
///
/// Mirrors the knobs of the legacy `FakeAiService`: models, reply, a typed
/// error, optional gates, scripted events and a caller-controlled stream.
class FakeAiGateway implements AiGateway {
  FakeAiGateway({
    GatewayCallCounter? counter,
    List<AiModel>? models,
    this.reply = const AiReply(content: defaultReplyContent),
    this.error,
    this.replyGate,
    this.modelsGate,
    this.streamEvents,
    this.streamDelay,
    this.streamController,
  }) : counter = counter ?? GatewayCallCounter(),
       models = models ?? defaultModels;

  static const String defaultReplyContent = 'Hello from the fake model';

  static final List<AiModel> defaultModels = <AiModel>[
    AiModel.fromId('deepseek-ai/DeepSeek-V4.1-Flash'),
    AiModel.fromId('zai-org/GLM-5.3-Flash'),
    AiModel.fromId('nvidia/NVIDIA-Nemotron-3.5-Super-VL-120B-A12B-NVFP4'),
  ];

  static const List<AiModel> widgetModels = <AiModel>[
    AiModel(id: 'deepseek-ai/DeepSeek-V4.1-Flash', displayName: 'DeepSeek'),
    AiModel(id: 'zai-org/GLM-5.3-Flash', displayName: 'GLM'),
    AiModel(
      id: 'nvidia/NVIDIA-Nemotron-3.5-Super-VL-120B-A12B-NVFP4',
      displayName: 'Nemotron',
    ),
  ];

  final GatewayCallCounter counter;
  List<AiModel> models;
  AiReply reply;
  AiErrorException? error;
  Completer<AiReply>? replyGate;
  Completer<List<AiModel>>? modelsGate;
  List<AiEvent>? streamEvents;
  Duration? streamDelay;
  StreamController<AiEvent>? streamController;

  /// Every `complete`/`stream` request, in call order.
  final List<AiRequest> requests = <AiRequest>[];

  int get listModelsCalls => counter.listModelsCalls;
  int get completeCalls => counter.completeCalls;
  int get streamCalls => counter.streamCalls;
  bool disposed = false;

  AiRequest? get lastRequest => requests.isEmpty ? null : requests.last;

  @override
  Future<List<AiModel>> listModels() async {
    counter.listModelsCalls++;
    final Completer<List<AiModel>>? gate = modelsGate;
    if (gate != null) return gate.future;
    final AiErrorException? failure = error;
    if (failure != null) throw failure;
    return List<AiModel>.unmodifiable(models);
  }

  @override
  Future<AiReply> complete(AiRequest request) async {
    counter.completeCalls++;
    requests.add(request);
    final Completer<AiReply>? gate = replyGate;
    if (gate != null) return gate.future;
    final AiErrorException? failure = error;
    if (failure != null) throw failure;
    return reply;
  }

  @override
  Stream<AiEvent> stream(AiRequest request) {
    counter.streamCalls++;
    requests.add(request);
    final StreamController<AiEvent>? controller = streamController;
    if (controller != null) return controller.stream;
    return _streamFrom();
  }

  Stream<AiEvent> _streamFrom() async* {
    final Completer<AiReply>? gate = replyGate;
    if (gate != null) {
      final AiReply gated = await gate.future;
      yield AiDelta(content: gated.content, reasoning: gated.reasoning ?? '');
      yield AiFinished(finishReason: gated.finishReason);
      return;
    }
    final AiErrorException? failure = error;
    if (failure != null) {
      yield AiFailure(failure.error);
      return;
    }
    final List<AiEvent>? events = streamEvents;
    if (events != null) {
      for (final AiEvent event in events) {
        final Duration? delay = streamDelay;
        if (delay != null) await Future<void>.delayed(delay);
        yield event;
      }
      return;
    }
    yield AiDelta(content: reply.content, reasoning: reply.reasoning ?? '');
    yield AiFinished(finishReason: reply.finishReason);
  }

  @override
  void dispose() {
    disposed = true;
  }
}

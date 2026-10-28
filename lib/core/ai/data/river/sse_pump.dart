import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../domain/ai_service.dart';
import 'http_error_mapper.dart';
import 'sse_protocol.dart';

/// Owns the lifecycle of one streamed SSE turn: lazy request start, byte and
/// character caps, idle timeout, terminal event, cancellation and the matching
/// request accounting.
///
/// The stream is returned immediately; nothing is sent until it is listened
/// to. A controller with an onCancel callback is used instead of an `async*`
/// generator because cancellation MUST reach the HTTP body promptly.
class SsePump {
  SsePump({
    required this.client,
    required this.timeout,
    required this.newRequest,
    required this.onBegin,
    required this.onEnd,
    this.validate,
    this.errorFor,
    this.maxResponseBytes = SseProtocol.maxResponseBytes,
    this.maxResponseChars = SseProtocol.maxResponseChars,
  });

  final http.Client client;

  /// Connect/read budget per request, also used as the per-event idle timeout.
  final Duration timeout;

  /// Builds the request lazily, on first listen.
  ///
  /// The pump hands over a trigger that completes when the caller cancels, so
  /// an in-flight send is aborted instead of being left on the wire.
  final http.BaseRequest Function(Future<void> abortTrigger) newRequest;

  /// Runs before the request is sent; throws [AiException] to fail closed.
  final void Function()? validate;

  /// Maps a non-200 response onto the typed error taxonomy.
  final Future<AiException> Function(http.StreamedResponse response)? errorFor;

  final void Function() onBegin;
  final void Function() onEnd;

  /// Upper bound on the bytes read from the body.
  final int maxResponseBytes;

  /// Upper bound on the text one streamed turn may emit.
  final int maxResponseChars;

  // Cancelled through _stopReading() and the controller's onCancel below;
  // the analyzer cannot follow the indirect cancel, so suppress the lint.
  // ignore: cancel_subscriptions
  StreamSubscription<String>? _lineSubscription;
  late final StreamController<AiStreamEvent> _controller;
  final Completer<void> _abort = Completer<void>();
  var _cancelled = false;
  var _requestBegun = false;
  var _requestEnded = false;
  var _sawDone = false;
  var _sawFinishReason = false;
  var _streamedChars = 0;

  /// Starts the pump. Nothing is sent until the returned stream is listened to.
  Stream<AiStreamEvent> start() {
    _controller = StreamController<AiStreamEvent>(
      onListen: () => unawaited(_run()),
      onCancel: _cancel,
    );
    return _controller.stream;
  }

  Future<void> _run() async {
    try {
      validate?.call();
    } on AiException catch (error, stackTrace) {
      _emitFailure(error, stackTrace);
      if (!_cancelled) _closeIfOpen();
      return;
    }
    _requestBegun = true;
    onBegin();
    try {
      final response = await client
          .send(newRequest(_abort.future))
          .timeout(
            timeout,
            onTimeout: () {
              // The send is still on the wire; abort it instead of leaving
              // the request alive after the caller was told it timed out.
              if (!_abort.isCompleted) _abort.complete();
              throw TimeoutException('The request timed out.');
            },
          );
      if (_cancelled) {
        // The listener went away while the headers were in flight; do not
        // read the body at all.
        unawaited(response.stream.listen(null).cancel());
        _endRequestOnce();
        return;
      }
      if (response.statusCode != 200) {
        throw await _errorFor(response);
      }
      _listen(response);
    } on AiException catch (error, stackTrace) {
      _fail(error, stackTrace);
    } catch (error, stackTrace) {
      _fail(HttpErrorMapper.mapTransportError(error), stackTrace);
    }
  }

  void _listen(http.StreamedResponse response) {
    // River streams server-sent events: lines of `data: {json}` terminated by
    // `data: [DONE]`.
    //
    // The timeout is a per-event IDLE timeout: `send()` succeeding says
    // nothing about the body, so without it a provider that sends headers and
    // then goes quiet hangs the request forever.
    //
    // The byte cap runs BEFORE line buffering: a single endless `data:` line
    // with no newline must be cut off rather than buffered whole.
    final Stream<String> lines = SseProtocol.capBytes(
      response.stream.timeout(
        timeout,
        onTimeout: (sink) {
          sink.addError(
            const AiException(
              AiErrorType.network,
              'The provider stopped sending data.',
            ),
          );
          sink.close();
        },
      ),
      maxResponseBytes,
    ).transform(utf8.decoder).transform(const LineSplitter());

    _lineSubscription = lines.listen(
      _onLine,
      onError: (Object error, StackTrace stackTrace) {
        _fail(HttpErrorMapper.mapTransportError(error), stackTrace);
      },
      onDone: () {
        // A provider that closes the stream without its terminal frame cut
        // the answer off only when it never reported a finish_reason either;
        // `stop` is complete, and `length` is classified by the caller.
        _emitEvent(
          AiStreamEvent(done: true, truncated: !_sawDone && !_sawFinishReason),
        );
        _closeIfOpen();
        _endRequestOnce();
      },
      cancelOnError: true,
    );
  }

  void _onLine(String line) {
    if (_cancelled) return;
    final AiStreamEvent? event;
    try {
      event = SseProtocol.decodeLine(line);
    } on AiException catch (error, stackTrace) {
      _fail(error, stackTrace);
      return;
    } catch (_, stackTrace) {
      // A malformed frame must never escape this callback: an uncaught error
      // here leaves the request open and the caller waiting forever for a
      // terminal event.
      _fail(
        const AiException(
          AiErrorType.unknown,
          'The provider sent an unexpected response.',
        ),
        stackTrace,
      );
      return;
    }
    if (event == null) return;
    _streamedChars += event.contentDelta.length + event.reasoningDelta.length;
    if (_streamedChars > maxResponseChars) {
      _fail(SseProtocol.tooLarge(), StackTrace.current);
      return;
    }
    final String? finishReason = event.finishReason;
    if (finishReason != null && finishReason.isNotEmpty) {
      _sawFinishReason = true;
    }
    _emitEvent(event);
    if (event.done) {
      _sawDone = true;
      _stopReading();
      _closeIfOpen();
      _endRequestOnce();
    }
  }

  Future<void>? _cancel() {
    _cancelled = true;
    // Aborts a send that has not produced headers yet. Without this the
    // request stays on the wire until the provider answers; the shared client
    // does not need to be closed for it.
    if (!_abort.isCompleted) _abort.complete();
    _endRequestOnce();
    final StreamSubscription<String>? subscription = _lineSubscription;
    _lineSubscription = null;
    if (subscription != null) return subscription.cancel();
    return null;
  }

  void _stopReading() {
    final StreamSubscription<String>? subscription = _lineSubscription;
    _lineSubscription = null;
    if (subscription != null) unawaited(subscription.cancel());
  }

  void _emitEvent(AiStreamEvent event) {
    if (_cancelled || _controller.isClosed) return;
    _controller.add(event);
  }

  void _fail(Object error, StackTrace stackTrace) {
    _emitFailure(error, stackTrace);
    _stopReading();
    _closeIfOpen();
    _endRequestOnce();
  }

  void _emitFailure(Object error, StackTrace stackTrace) {
    if (_cancelled || _controller.isClosed) return;
    _controller.addError(error, stackTrace);
  }

  void _closeIfOpen() {
    if (!_controller.isClosed) _controller.close();
  }

  void _endRequestOnce() {
    if (!_requestBegun || _requestEnded) return;
    _requestEnded = true;
    onEnd();
  }

  Future<AiException> _errorFor(http.StreamedResponse response) {
    final Future<AiException> Function(http.StreamedResponse)? mapper =
        errorFor;
    if (mapper != null) return mapper(response);
    return Future<AiException>.value(
      HttpErrorMapper.errorForStatus(response.statusCode, ''),
    );
  }
}

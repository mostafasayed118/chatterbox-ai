import 'package:chat_ai_app/features/chat/domain/ports/speech_to_text_port.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/voice_input_controller.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeSpeech implements SpeechToTextPort {
  _FakeSpeech({this.available = true, this.failListen = false});

  bool available;
  bool failListen;
  int initializeCalls = 0;
  int stopCalls = 0;
  String? localeId;
  void Function(String text, bool isFinal)? onResult;

  @override
  Future<bool> initialize() async {
    initializeCalls++;
    return available;
  }

  @override
  Future<void> listen({
    required String localeId,
    required void Function(String text, bool isFinal) onResult,
  }) async {
    if (failListen) throw StateError('engine failed');
    this.localeId = localeId;
    this.onResult = onResult;
  }

  @override
  Future<void> stop() async {
    stopCalls++;
  }
}

void main() {
  test('partials append to the typed text and a final result stops', () async {
    final port = _FakeSpeech();
    final text = TextEditingController(text: 'note: ');
    final controller = VoiceInputController(
      port: port,
      text: text,
      localeId: 'ar-EG',
    );

    expect(await controller.start(), isTrue);
    expect(port.localeId, 'ar-EG');
    expect(controller.isListening, isTrue);

    port.onResult!('مرحبا', false);
    expect(text.text, 'note: مرحبا');

    port.onResult!('مرحبا بالعالم', true);
    expect(text.text, 'note: مرحبا بالعالم');
    expect(controller.isListening, isFalse);
  });

  test('a final result notifies the owner once', () async {
    final port = _FakeSpeech();
    var finished = 0;
    final controller = VoiceInputController(
      port: port,
      text: TextEditingController(),
      localeId: 'ar-EG',
      onFinished: () => finished++,
    );
    await controller.start();

    port.onResult!('مرحبا', true);
    port.onResult!('مرحبا', true);

    expect(finished, 1);
  });

  test('an unavailable engine refuses without touching the text', () async {
    final port = _FakeSpeech(available: false);
    final text = TextEditingController(text: 'keep');
    final controller = VoiceInputController(
      port: port,
      text: text,
      localeId: 'en-US',
    );

    expect(await controller.start(), isFalse);
    expect(text.text, 'keep');
    expect(controller.isListening, isFalse);
  });

  test('stop is idempotent and calls the port once', () async {
    final port = _FakeSpeech();
    final controller = VoiceInputController(
      port: port,
      text: TextEditingController(),
      localeId: 'en-US',
    );
    await controller.start();

    await controller.stop();
    await controller.stop();

    expect(port.stopCalls, 1);
    expect(controller.isListening, isFalse);
  });

  test('a listen failure resets the listening state', () async {
    final port = _FakeSpeech(failListen: true);
    final controller = VoiceInputController(
      port: port,
      text: TextEditingController(),
      localeId: 'en-US',
    );

    await expectLater(controller.start(), throwsA(isA<StateError>()));
    expect(controller.isListening, isFalse);
  });
}

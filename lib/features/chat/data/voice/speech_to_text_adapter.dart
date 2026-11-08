import 'package:chat_ai_app/features/chat/domain/ports/speech_to_text_port.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Android/iOS on-device dictation. The provider stays null on web.
final class SpeechToTextAdapter implements SpeechToTextPort {
  SpeechToTextAdapter([SpeechToText? speech])
    : _speech = speech ?? SpeechToText();

  final SpeechToText _speech;

  @override
  Future<bool> initialize() => _speech.initialize();

  @override
  Future<void> listen({
    required String localeId,
    required void Function(String text, bool isFinal) onResult,
  }) async {
    await _speech.listen(
      onResult:
          (result) => onResult(result.recognizedWords, result.finalResult),
      listenOptions: SpeechListenOptions(
        partialResults: true,
        localeId: localeId,
      ),
    );
  }

  @override
  Future<void> stop() => _speech.stop();
}

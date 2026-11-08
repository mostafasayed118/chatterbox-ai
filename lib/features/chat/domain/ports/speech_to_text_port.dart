/// On-device speech recognition used by the composer's voice note.
abstract interface class SpeechToTextPort {
  /// Initializes the engine and requests microphone permission once.
  Future<bool> initialize();

  /// Starts a dictation session; [onResult] receives cumulative text and
  /// whether the engine considers it final.
  Future<void> listen({
    required String localeId,
    required void Function(String text, bool isFinal) onResult,
  });

  Future<void> stop();
}

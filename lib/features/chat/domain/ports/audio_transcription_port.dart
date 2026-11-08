import 'dart:typed_data';

/// Turns an external audio file into text.
abstract interface class AudioTranscriptionPort {
  Future<String> transcribe(
    Uint8List bytes, {
    required String fileName,
    required String mime,
  });
}

/// The endpoint rejected the file or returned an unusable body.
final class AudioTranscriptionFailure implements Exception {
  const AudioTranscriptionFailure(this.message);

  final String message;

  @override
  String toString() => 'AudioTranscriptionFailure: $message';
}

import 'dart:typed_data';

/// On-device optical character recognition.
abstract interface class OcrPort {
  /// Recognizes text in [image]; [languages] is a Tesseract language list such
  /// as `ara+eng`.
  Future<String> recognize(Uint8List image, {required String languages});
}

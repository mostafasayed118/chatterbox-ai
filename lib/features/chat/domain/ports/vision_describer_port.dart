import 'dart:typed_data';

/// Describes an image for a model that cannot consume images directly.
abstract interface class VisionDescriberPort {
  Future<String> describe(
    Uint8List bytes, {
    required String mime,
    required String modelId,
  });
}

import 'dart:typed_data';

/// Prepares an image for the provider: strips metadata, bakes EXIF orientation
/// and bounds the longest edge.
abstract interface class ImageTransformPort {
  Future<Uint8List> prepare(
    Uint8List bytes, {
    required String mime,
    required int maxDimension,
  });
}

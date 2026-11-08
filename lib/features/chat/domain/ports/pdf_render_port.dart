import 'dart:typed_data';

/// Renders document pages to PNG bytes for the image path.
abstract interface class PdfRenderPort {
  /// Renders up to [maxPages] pages, each with its longest edge at most
  /// [maxDimension] pixels.
  Future<List<Uint8List>> renderPages(
    Uint8List bytes, {
    required int maxPages,
    required int maxDimension,
  });
}

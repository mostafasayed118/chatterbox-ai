import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../../domain/entities/draft_attachment.dart';
import '../../domain/ports/image_transform_port.dart';

/// Decodes, bakes EXIF orientation, strips metadata and re-encodes an image.
final class ImageTransformAdapter implements ImageTransformPort {
  const ImageTransformAdapter();

  @override
  Future<Uint8List> prepare(
    Uint8List bytes, {
    required String mime,
    required int maxDimension,
  }) async {
    final img.Image? decoded = img.decodeImage(bytes);
    if (decoded == null) {
      throw const UnsupportedAttachment('The picked file is not an image.');
    }
    final img.Image oriented = img.bakeOrientation(decoded);
    final int longest = math.max(oriented.width, oriented.height);
    final img.Image resized =
        longest <= maxDimension
            ? oriented
            : img.copyResize(
              oriented,
              width: oriented.width >= oriented.height ? maxDimension : null,
              height: oriented.height > oriented.width ? maxDimension : null,
              interpolation: img.Interpolation.average,
            );
    // Re-encoding writes fresh pixels and no EXIF/GPS blocks.
    final List<int> encoded =
        mime == 'image/png'
            ? img.encodePng(resized)
            : img.encodeJpg(resized, quality: 88);
    return Uint8List.fromList(encoded);
  }
}

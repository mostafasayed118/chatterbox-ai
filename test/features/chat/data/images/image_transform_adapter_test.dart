import 'dart:convert';
import 'dart:typed_data';

import 'package:chat_ai_app/features/chat/data/images/image_transform_adapter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  test('a wide image is bounded and re-encoded without metadata', () async {
    final img.Image source = img.Image(width: 3000, height: 1000);
    img.fill(source, color: img.ColorRgb8(200, 30, 30));
    final Uint8List input = Uint8List.fromList(img.encodeJpg(source));

    final Uint8List output = await const ImageTransformAdapter().prepare(
      input,
      mime: 'image/jpeg',
      maxDimension: 1000,
    );

    final img.Image resized = img.decodeJpg(output)!;
    expect(resized.width, 1000);
    expect(resized.height, 333);
    expect(latin1.decode(output, allowInvalid: true), isNot(contains('Exif')));
  });

  test('a file that is not an image is refused', () async {
    expect(
      () => const ImageTransformAdapter().prepare(
        Uint8List.fromList(<int>[1, 2, 3]),
        mime: 'image/png',
        maxDimension: 1024,
      ),
      throwsA(isA<Exception>()),
    );
  });
}

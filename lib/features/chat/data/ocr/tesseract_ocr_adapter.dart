import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_tesseract_ocr/flutter_tesseract_ocr.dart';
import 'package:path_provider/path_provider.dart';

import '../../domain/ports/ocr_port.dart';

/// Tesseract4Android adapter; the traineddata files ship under `assets/tessdata`.
final class TesseractOcrAdapter implements OcrPort {
  const TesseractOcrAdapter();

  @override
  Future<String> recognize(Uint8List image, {required String languages}) async {
    final Directory directory = await getTemporaryDirectory();
    final File file = File(
      '${directory.path}${Platform.pathSeparator}'
      'ocr_${DateTime.now().microsecondsSinceEpoch}.png',
    );
    await file.writeAsBytes(image, flush: true);
    try {
      return await FlutterTesseractOcr.extractText(
        file.path,
        language: languages,
        args: <String, String>{'preserve_interword_spaces': '1'},
      );
    } finally {
      if (await file.exists()) await file.delete();
    }
  }
}

/// Native factory; the stub returns null on web.
OcrPort? createOcrPort() => const TesseractOcrAdapter();

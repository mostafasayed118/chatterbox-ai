import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:pdfrx/pdfrx.dart';

import '../../domain/ports/document_text_port.dart';
import '../../domain/ports/pdf_render_port.dart';

/// pdfrx-backed document adapter used by the Android build.
///
/// The engine is initialized once in `main.dart` with
/// `pdfrxFlutterInitialize()`; this adapter never touches the UI.
final class PdfrxDocumentAdapter implements DocumentTextPort, PdfRenderPort {
  const PdfrxDocumentAdapter();

  @override
  Future<String> extractText(Uint8List bytes, {required int maxPages}) async {
    final PdfDocument document = await PdfDocument.openData(bytes);
    try {
      final StringBuffer buffer = StringBuffer();
      for (final PdfPage page in document.pages.take(maxPages)) {
        final PdfPageRawText? text = await page.loadText();
        if (text == null || text.fullText.trim().isEmpty) continue;
        if (buffer.isNotEmpty) buffer.write('\n\n');
        buffer.write(text.fullText);
      }
      return buffer.toString();
    } finally {
      await document.dispose();
    }
  }

  @override
  Future<List<Uint8List>> renderPages(
    Uint8List bytes, {
    required int maxPages,
    required int maxDimension,
  }) async {
    final PdfDocument document = await PdfDocument.openData(bytes);
    try {
      final List<Uint8List> pages = <Uint8List>[];
      for (final PdfPage page in document.pages.take(maxPages)) {
        final double longest =
            page.width > page.height ? page.width : page.height;
        final double scale = maxDimension / longest;
        final int width = (page.width * scale).round().clamp(1, maxDimension);
        final int height = (page.height * scale).round().clamp(1, maxDimension);
        final PdfImage? rendered = await page.render(
          fullWidth: width.toDouble(),
          fullHeight: height.toDouble(),
        );
        if (rendered == null) continue;
        try {
          final img.Image image = img.Image.fromBytes(
            width: rendered.width,
            height: rendered.height,
            bytes: rendered.pixels.buffer,
            order: img.ChannelOrder.bgra,
          );
          pages.add(Uint8List.fromList(img.encodePng(image)));
        } finally {
          rendered.dispose();
        }
      }
      return pages;
    } finally {
      await document.dispose();
    }
  }
}

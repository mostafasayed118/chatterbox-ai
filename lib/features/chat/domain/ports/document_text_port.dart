import 'dart:typed_data';

/// Extracts the text layer of a document.
abstract interface class DocumentTextPort {
  /// Returns the text of the first [maxPages] pages, or an empty string when
  /// the document has no usable text layer.
  Future<String> extractText(Uint8List bytes, {required int maxPages});
}

import 'dart:typed_data';

import 'attachment.dart';

/// A picked file before normalization.
final class DraftAttachment {
  const DraftAttachment({
    required this.id,
    required this.name,
    required this.mime,
    required this.kind,
    required this.bytes,
  });

  final String id;
  final String name;
  final String mime;
  final InputKind kind;
  final Uint8List bytes;

  int get sizeBytes => bytes.length;
}

/// A draft the pipeline converted into something a model can consume.
sealed class NormalizedAttachment {
  const NormalizedAttachment(this.attachment);

  final Attachment attachment;
}

/// Text the model receives as a `TextPart`.
final class TextAttachment extends NormalizedAttachment {
  const TextAttachment(super.attachment, this.text);

  final String text;
}

/// Bytes the model receives as an `ImagePart`.
final class ImageAttachment extends NormalizedAttachment {
  const ImageAttachment(super.attachment, this.bytes);

  final Uint8List bytes;
}

/// No path can convert this file.
final class UnsupportedAttachment implements Exception {
  const UnsupportedAttachment(this.message);

  final String message;

  @override
  String toString() => 'UnsupportedAttachment: $message';
}

/// The PDF has no usable text layer; the caller must render its pages.
final class EmptyPdfText implements Exception {
  const EmptyPdfText();

  @override
  String toString() => 'EmptyPdfText';
}

/// The file exceeds the configured limit.
final class AttachmentTooLarge implements Exception {
  const AttachmentTooLarge(this.message);

  final String message;

  @override
  String toString() => 'AttachmentTooLarge: $message';
}

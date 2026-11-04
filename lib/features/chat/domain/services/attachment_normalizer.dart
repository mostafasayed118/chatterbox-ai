import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'package:chat_ai_app/core/ai/domain/advanced_settings.dart';

import '../entities/attachment.dart';
import '../entities/draft_attachment.dart';
import '../ports/document_text_port.dart';

/// Converts a picked file into the part the selected model can consume.
///
/// Text, code, CSV and JSON become text; PDFs use their text layer when it is
/// substantial, otherwise [EmptyPdfText] tells the caller to render pages.
final class AttachmentNormalizer {
  const AttachmentNormalizer({DocumentTextPort? documents})
    : _documents = documents;

  /// A PDF text layer shorter than this is treated as a scan.
  static const int minimumPdfTextLength = 40;

  final DocumentTextPort? _documents;

  Future<NormalizedAttachment> normalize(
    DraftAttachment draft, {
    required AdvancedSettings limits,
  }) async {
    if (draft.sizeBytes > limits.maxAttachmentBytes) {
      throw AttachmentTooLarge(
        '${draft.name} is larger than the configured attachment limit.',
      );
    }

    switch (draft.kind) {
      case InputKind.image:
        return ImageAttachment(_metadata(draft), draft.bytes);
      case InputKind.pdf:
        return _normalizePdf(draft, limits);
      case InputKind.audio:
      case InputKind.video:
        throw UnsupportedAttachment(
          '${draft.name}: audio and video are not supported yet.',
        );
      case InputKind.text:
      case InputKind.file:
        return _normalizeText(draft, limits);
    }
  }

  Future<NormalizedAttachment> _normalizePdf(
    DraftAttachment draft,
    AdvancedSettings limits,
  ) async {
    final DocumentTextPort? documents = _documents;
    if (documents == null) {
      throw UnsupportedAttachment(
        '${draft.name}: PDF text extraction is not available on this platform.',
      );
    }
    final String text = await documents.extractText(
      draft.bytes,
      maxPages: limits.pdfOcrPages,
    );
    if (text.trim().length < minimumPdfTextLength) {
      throw const EmptyPdfText();
    }
    return TextAttachment(
      _metadata(
        draft,
        derivedText: text,
        provenance: AttachmentProvenance.native,
      ),
      text,
    );
  }

  NormalizedAttachment _normalizeText(
    DraftAttachment draft,
    AdvancedSettings limits,
  ) {
    if (draft.sizeBytes > limits.textFileBytes) {
      throw AttachmentTooLarge(
        '${draft.name} is larger than the configured text-file limit.',
      );
    }
    if (draft.bytes.contains(0)) {
      throw UnsupportedAttachment(
        '${draft.name}: the file is binary, not text.',
      );
    }
    final String body = _decode(draft.bytes);
    final String language = _languageHint(draft.name);
    final String text =
        'File: ${_baseName(draft.name)}${language.isEmpty ? '' : ' ($language)'}'
        '\n\n$body';
    return TextAttachment(_metadata(draft, derivedText: text), text);
  }

  Attachment _metadata(
    DraftAttachment draft, {
    String? derivedText,
    AttachmentProvenance provenance = AttachmentProvenance.native,
  }) {
    return Attachment(
      id: draft.id,
      kind: draft.kind,
      mime: draft.mime,
      name: draft.name,
      sizeBytes: draft.sizeBytes,
      sha256: sha256.convert(draft.bytes).toString(),
      derivedText: derivedText,
      provenance: provenance,
    );
  }

  static String _decode(List<int> bytes) {
    try {
      return utf8.decode(bytes);
    } on FormatException {
      return latin1.decode(bytes);
    }
  }

  static String _baseName(String name) {
    final int slash = name.lastIndexOf(RegExp(r'[/\\]'));
    return slash < 0 ? name : name.substring(slash + 1);
  }

  static String _languageHint(String name) {
    final String lower = name.toLowerCase();
    for (final MapEntry<String, String> entry in _languages.entries) {
      if (lower.endsWith(entry.key)) return entry.value;
    }
    return '';
  }

  static const Map<String, String> _languages = <String, String>{
    '.dart': 'Dart',
    '.py': 'Python',
    '.js': 'JavaScript',
    '.ts': 'TypeScript',
    '.json': 'JSON',
    '.md': 'Markdown',
    '.csv': 'CSV',
    '.html': 'HTML',
    '.css': 'CSS',
    '.sql': 'SQL',
    '.yaml': 'YAML',
    '.yml': 'YAML',
    '.txt': 'Text',
  };
}

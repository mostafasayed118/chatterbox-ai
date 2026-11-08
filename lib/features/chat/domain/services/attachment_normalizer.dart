import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'package:chat_ai_app/core/ai/domain/advanced_settings.dart';

import '../entities/attachment.dart';
import '../entities/draft_attachment.dart';
import '../ports/audio_transcription_port.dart';
import '../ports/document_text_port.dart';
import '../ports/image_transform_port.dart';
import '../ports/ocr_port.dart';
import '../ports/pdf_render_port.dart';
import '../ports/video_frame_port.dart';
import '../ports/vision_describer_port.dart';

/// Converts a picked file into the part the selected model can consume.
///
/// Text, code, CSV and JSON become text; PDFs use their text layer when it is
/// substantial, otherwise [EmptyPdfText] tells the caller to render pages.
/// Images are cleaned and either sent natively or described by a vision model.
final class AttachmentNormalizer {
  const AttachmentNormalizer({
    DocumentTextPort? documents,
    ImageTransformPort? images,
    VisionDescriberPort? describer,
    PdfRenderPort? renderer,
    AudioTranscriptionPort? transcriptions,
    VideoFramePort? videos,
    OcrPort? ocr,
  }) : _documents = documents,
       _images = images,
       _describer = describer,
       _renderer = renderer,
       _transcriptions = transcriptions,
       _videos = videos,
       _ocr = ocr;

  /// A PDF text layer shorter than this is treated as a scan.
  static const int minimumPdfTextLength = 40;

  final DocumentTextPort? _documents;
  final ImageTransformPort? _images;
  final VisionDescriberPort? _describer;
  final PdfRenderPort? _renderer;
  final AudioTranscriptionPort? _transcriptions;
  final VideoFramePort? _videos;
  final OcrPort? _ocr;

  Future<NormalizedAttachment> normalize(
    DraftAttachment draft, {
    required AdvancedSettings limits,
    bool supportsVision = false,
    String? visionModelId,
  }) async {
    if (draft.sizeBytes > limits.maxAttachmentBytes) {
      throw AttachmentTooLarge(
        '${draft.name} is larger than the configured attachment limit.',
      );
    }

    switch (draft.kind) {
      case InputKind.image:
        return _normalizeImage(
          draft,
          limits,
          supportsVision: supportsVision,
          visionModelId: visionModelId,
        );
      case InputKind.pdf:
        return _normalizePdf(draft, limits, visionModelId: visionModelId);
      case InputKind.audio:
        return _normalizeAudio(draft);
      case InputKind.video:
        return _normalizeVideo(draft, limits, visionModelId: visionModelId);
      case InputKind.text:
      case InputKind.file:
        return _normalizeText(draft, limits);
    }
  }

  Future<NormalizedAttachment> _normalizeImage(
    DraftAttachment draft,
    AdvancedSettings limits, {
    required bool supportsVision,
    String? visionModelId,
  }) async {
    Uint8List prepared = draft.bytes;
    final ImageTransformPort? transform = _images;
    if (transform != null) {
      prepared = await transform.prepare(
        draft.bytes,
        mime: draft.mime,
        maxDimension: limits.imageMaxDimension,
      );
    }

    if (supportsVision) {
      return ImageAttachment(_metadata(draft), prepared);
    }

    final VisionDescriberPort? describer = _describer;
    if (describer != null) {
      final String description = await describer.describe(
        prepared,
        mime: draft.mime,
        modelId: visionModelId ?? '',
      );
      return TextAttachment(
        _metadata(
          draft,
          derivedText: description,
          provenance: AttachmentProvenance.visionModel,
        ),
        description,
      );
    }

    final OcrPort? ocr = _ocr;
    if (ocr != null) {
      final String text = await ocr.recognize(prepared, languages: 'ara+eng');
      if (text.trim().isNotEmpty) {
        return TextAttachment(
          _metadata(
            draft,
            derivedText: text,
            provenance: AttachmentProvenance.ocr,
          ),
          text,
        );
      }
    }

    throw UnsupportedAttachment(
      '${draft.name}: the selected model has no vision support, no vision '
      'fallback model is available, and OCR found no text.',
    );
  }

  Future<NormalizedAttachment> _normalizePdf(
    DraftAttachment draft,
    AdvancedSettings limits, {
    String? visionModelId,
  }) async {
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
      return _renderPdfPages(draft, limits, visionModelId: visionModelId);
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

  /// Renders a scanned PDF and describes each page for the model.
  Future<NormalizedAttachment> _renderPdfPages(
    DraftAttachment draft,
    AdvancedSettings limits, {
    String? visionModelId,
  }) async {
    final PdfRenderPort? renderer = _renderer;
    if (renderer == null) throw const EmptyPdfText();
    final List<Uint8List> pages = await renderer.renderPages(
      draft.bytes,
      maxPages: limits.pdfOcrPages,
      maxDimension: limits.imageMaxDimension,
    );
    if (pages.isEmpty) throw const EmptyPdfText();

    final StringBuffer combined = StringBuffer();
    for (var i = 0; i < pages.length; i++) {
      final NormalizedAttachment page = await _normalizeImage(
        DraftAttachment(
          id: '${draft.id}-p${i + 1}',
          name: '${draft.name} page ${i + 1}',
          mime: 'image/png',
          kind: InputKind.image,
          bytes: pages[i],
        ),
        limits,
        supportsVision: false,
        visionModelId: visionModelId,
      );
      if (page is! TextAttachment) continue;
      if (combined.isNotEmpty) combined.write('\n\n');
      combined.write('Page ${i + 1}:\n${page.text}');
    }
    final String text = combined.toString();
    if (text.isEmpty) throw const EmptyPdfText();
    return TextAttachment(
      _metadata(
        draft,
        derivedText: text,
        provenance: AttachmentProvenance.frames,
      ),
      text,
    );
  }

  Future<NormalizedAttachment> _normalizeVideo(
    DraftAttachment draft,
    AdvancedSettings limits, {
    String? visionModelId,
  }) async {
    final VideoFramePort? videos = _videos;
    if (videos == null) {
      throw UnsupportedAttachment(
        '${draft.name}: video frames are not available on this platform.',
      );
    }
    final List<Uint8List> frames = await videos.extractFrames(
      draft.bytes,
      fileName: draft.name,
      count: limits.videoFrames,
      maxDimension: limits.imageMaxDimension,
    );
    if (frames.isEmpty) {
      throw UnsupportedAttachment('${draft.name}: no video frame was decoded.');
    }
    final StringBuffer combined = StringBuffer();
    for (var i = 0; i < frames.length; i++) {
      final NormalizedAttachment frame = await _normalizeImage(
        DraftAttachment(
          id: '${draft.id}-f${i + 1}',
          name: '${draft.name} frame ${i + 1}',
          mime: 'image/jpeg',
          kind: InputKind.image,
          bytes: frames[i],
        ),
        limits,
        supportsVision: false,
        visionModelId: visionModelId,
      );
      if (frame is! TextAttachment) continue;
      if (combined.isNotEmpty) combined.write('\n\n');
      combined.write('Frame ${i + 1}:\n${frame.text}');
    }
    final String text = combined.toString();
    if (text.isEmpty) {
      throw UnsupportedAttachment(
        '${draft.name}: no frame could be described.',
      );
    }
    return TextAttachment(
      _metadata(
        draft,
        derivedText: text,
        provenance: AttachmentProvenance.frames,
      ),
      text,
    );
  }

  Future<NormalizedAttachment> _normalizeAudio(DraftAttachment draft) async {
    final AudioTranscriptionPort? transcriptions = _transcriptions;
    if (transcriptions == null) {
      throw UnsupportedAttachment(
        '${draft.name}: audio transcription is not configured.',
      );
    }
    final String text = await transcriptions.transcribe(
      draft.bytes,
      fileName: draft.name,
      mime: draft.mime,
    );
    if (text.trim().isEmpty) {
      throw UnsupportedAttachment(
        '${draft.name}: the audio produced no transcript.',
      );
    }
    return TextAttachment(
      _metadata(
        draft,
        derivedText: text,
        provenance: AttachmentProvenance.transcript,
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

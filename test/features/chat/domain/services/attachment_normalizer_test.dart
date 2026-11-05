import 'dart:convert';
import 'dart:typed_data';

import 'package:chat_ai_app/core/ai/domain/advanced_settings.dart';
import 'package:chat_ai_app/features/chat/domain/entities/attachment.dart';
import 'package:chat_ai_app/features/chat/domain/entities/draft_attachment.dart';
import 'package:chat_ai_app/features/chat/domain/ports/audio_transcription_port.dart';
import 'package:chat_ai_app/features/chat/domain/ports/document_text_port.dart';
import 'package:chat_ai_app/features/chat/domain/ports/image_transform_port.dart';
import 'package:chat_ai_app/features/chat/domain/ports/ocr_port.dart';
import 'package:chat_ai_app/features/chat/domain/ports/pdf_render_port.dart';
import 'package:chat_ai_app/features/chat/domain/ports/video_frame_port.dart';
import 'package:chat_ai_app/features/chat/domain/ports/vision_describer_port.dart';
import 'package:chat_ai_app/features/chat/domain/services/attachment_normalizer.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeDocuments implements DocumentTextPort {
  _FakeDocuments(this.text);

  String text;
  Uint8List? lastBytes;
  int? lastMaxPages;

  @override
  Future<String> extractText(Uint8List bytes, {required int maxPages}) async {
    lastBytes = bytes;
    lastMaxPages = maxPages;
    return text;
  }
}

class _FakeTransform implements ImageTransformPort {
  Uint8List? seen;
  int? dimension;

  @override
  Future<Uint8List> prepare(
    Uint8List bytes, {
    required String mime,
    required int maxDimension,
  }) async {
    seen = bytes;
    dimension = maxDimension;
    return Uint8List.fromList(<int>[9, 9, 9]);
  }
}

class _FakeDescriber implements VisionDescriberPort {
  String? seenModelId;

  @override
  Future<String> describe(
    Uint8List bytes, {
    required String mime,
    required String modelId,
  }) async {
    seenModelId = modelId;
    return 'A whiteboard with a diagram.';
  }
}

class _FakeOcr implements OcrPort {
  _FakeOcr(this.text);

  final String text;
  String? languages;

  @override
  Future<String> recognize(Uint8List image, {required String languages}) async {
    this.languages = languages;
    return text;
  }
}

class _FakeVideo implements VideoFramePort {
  _FakeVideo(this.frames);

  final List<Uint8List> frames;
  int? count;
  int? maxDimension;

  @override
  Future<List<Uint8List>> extractFrames(
    Uint8List bytes, {
    required String fileName,
    required int count,
    required int maxDimension,
  }) async {
    this.count = count;
    this.maxDimension = maxDimension;
    return frames;
  }
}

class _FakeRenderer implements PdfRenderPort {
  _FakeRenderer(this.pages);

  final List<Uint8List> pages;
  int? maxPages;
  int? maxDimension;

  @override
  Future<List<Uint8List>> renderPages(
    Uint8List bytes, {
    required int maxPages,
    required int maxDimension,
  }) async {
    this.maxPages = maxPages;
    this.maxDimension = maxDimension;
    return pages;
  }
}

class _FakeTranscription implements AudioTranscriptionPort {
  _FakeTranscription(this.text);

  final String text;
  String? seenName;

  @override
  Future<String> transcribe(
    Uint8List bytes, {
    required String fileName,
    required String mime,
  }) async {
    seenName = fileName;
    return text;
  }
}

DraftAttachment _draft({
  required String name,
  required String mime,
  required InputKind kind,
  required List<int> bytes,
  String id = 'a1',
}) {
  return DraftAttachment(
    id: id,
    name: name,
    mime: mime,
    kind: kind,
    bytes: Uint8List.fromList(bytes),
  );
}

void main() {
  test('UTF-8 text is decoded with its file name and language hint', () async {
    const normalizer = AttachmentNormalizer();
    final outcome = await normalizer.normalize(
      _draft(
        name: 'notes.txt',
        mime: 'text/plain',
        kind: InputKind.text,
        bytes: utf8.encode('hello world'),
      ),
      limits: AdvancedSettings.defaults,
    );

    expect(outcome, isA<TextAttachment>());
    final text = (outcome as TextAttachment).text;
    expect(text, contains('File: notes.txt'));
    expect(text, contains('hello world'));
    expect(outcome.attachment.kind, InputKind.text);
    expect(outcome.attachment.sizeBytes, 11);
    expect(outcome.attachment.sha256, isNotEmpty);
    expect(outcome.attachment.provenance, AttachmentProvenance.native);
  });

  test('a code extension gets a language hint', () async {
    const normalizer = AttachmentNormalizer();
    final outcome = await normalizer.normalize(
      _draft(
        name: 'main.dart',
        mime: 'application/octet-stream',
        kind: InputKind.file,
        bytes: utf8.encode('void main() {}'),
      ),
      limits: AdvancedSettings.defaults,
    );

    expect((outcome as TextAttachment).text, contains('Dart'));
  });

  test('invalid UTF-8 falls back to latin-1', () async {
    const normalizer = AttachmentNormalizer();
    final outcome = await normalizer.normalize(
      _draft(
        name: 'legacy.txt',
        mime: 'text/plain',
        kind: InputKind.text,
        bytes: <int>[0x63, 0x61, 0x66, 0xE9],
      ),
      limits: AdvancedSettings.defaults,
    );

    expect((outcome as TextAttachment).text, contains('café'));
  });

  test('a NUL byte is treated as unsupported binary', () async {
    const normalizer = AttachmentNormalizer();
    expect(
      () => normalizer.normalize(
        _draft(
          name: 'blob.bin',
          mime: 'application/octet-stream',
          kind: InputKind.file,
          bytes: <int>[0x00, 0x01, 0x02],
        ),
        limits: AdvancedSettings.defaults,
      ),
      throwsA(isA<UnsupportedAttachment>()),
    );
  });

  test('a text file over the configured cap is refused', () async {
    const normalizer = AttachmentNormalizer();
    expect(
      () => normalizer.normalize(
        _draft(
          name: 'big.txt',
          mime: 'text/plain',
          kind: InputKind.text,
          bytes: utf8.encode('x' * 32),
        ),
        limits: const AdvancedSettings(textFileBytes: 16),
      ),
      throwsA(isA<AttachmentTooLarge>()),
    );
  });

  test('a PDF text layer is extracted through the port', () async {
    final documents = _FakeDocuments(
      'the full contract text that is long enough to count as a text layer',
    );
    final normalizer = AttachmentNormalizer(documents: documents);
    final outcome = await normalizer.normalize(
      _draft(
        name: 'contract.pdf',
        mime: 'application/pdf',
        kind: InputKind.pdf,
        bytes: <int>[1, 2, 3],
      ),
      limits: const AdvancedSettings(pdfOcrPages: 7),
    );

    expect(documents.lastMaxPages, 7);
    expect((outcome as TextAttachment).text, documents.text);
    expect(outcome.attachment.kind, InputKind.pdf);
  });

  test('an empty PDF text layer reports that pages must be rendered', () async {
    final normalizer = AttachmentNormalizer(documents: _FakeDocuments('short'));
    expect(
      () => normalizer.normalize(
        _draft(
          name: 'scan.pdf',
          mime: 'application/pdf',
          kind: InputKind.pdf,
          bytes: <int>[1, 2, 3],
        ),
        limits: AdvancedSettings.defaults,
      ),
      throwsA(isA<EmptyPdfText>()),
    );
  });

  test('a scanned PDF renders its pages and describes each one', () async {
    final renderer = _FakeRenderer(<Uint8List>[
      Uint8List.fromList(<int>[1]),
      Uint8List.fromList(<int>[2]),
    ]);
    final normalizer = AttachmentNormalizer(
      documents: _FakeDocuments('short'),
      renderer: renderer,
      describer: _FakeDescriber(),
    );
    final outcome = await normalizer.normalize(
      _draft(
        name: 'scan.pdf',
        mime: 'application/pdf',
        kind: InputKind.pdf,
        bytes: <int>[1, 2, 3],
      ),
      limits: AdvancedSettings.defaults,
      visionModelId: 'vision-1',
    );

    final String text = (outcome as TextAttachment).text;
    expect(text, contains('Page 1:'));
    expect(text, contains('Page 2:'));
    expect(outcome.attachment.provenance, AttachmentProvenance.frames);
    expect(renderer.maxPages, 10);
    expect(renderer.maxDimension, 2048);
  });

  test('a PDF without a document port is unsupported', () async {
    const normalizer = AttachmentNormalizer();
    expect(
      () => normalizer.normalize(
        _draft(
          name: 'scan.pdf',
          mime: 'application/pdf',
          kind: InputKind.pdf,
          bytes: <int>[1],
        ),
        limits: AdvancedSettings.defaults,
      ),
      throwsA(isA<UnsupportedAttachment>()),
    );
  });

  test('a video is sampled into described frames', () async {
    final videos = _FakeVideo(<Uint8List>[
      Uint8List.fromList(<int>[1]),
      Uint8List.fromList(<int>[2]),
    ]);
    final normalizer = AttachmentNormalizer(
      videos: videos,
      describer: _FakeDescriber(),
    );
    final outcome = await normalizer.normalize(
      _draft(
        name: 'clip.mp4',
        mime: 'video/mp4',
        kind: InputKind.video,
        bytes: <int>[1, 2, 3],
      ),
      limits: AdvancedSettings.defaults,
      visionModelId: 'vision-1',
    );

    final String text = (outcome as TextAttachment).text;
    expect(text, contains('Frame 1:'));
    expect(text, contains('Frame 2:'));
    expect(outcome.attachment.provenance, AttachmentProvenance.frames);
    expect(videos.count, 3);
    expect(videos.maxDimension, 2048);
  });

  test('video without a frame port is unsupported', () async {
    const normalizer = AttachmentNormalizer();
    expect(
      () => normalizer.normalize(
        _draft(
          name: 'clip.mp4',
          mime: 'video/mp4',
          kind: InputKind.video,
          bytes: <int>[1],
        ),
        limits: AdvancedSettings.defaults,
      ),
      throwsA(isA<UnsupportedAttachment>()),
    );
  });

  test('an audio file is transcribed with transcript provenance', () async {
    final transcriptions = _FakeTranscription(' transcribed text ');
    final normalizer = AttachmentNormalizer(transcriptions: transcriptions);
    final outcome = await normalizer.normalize(
      _draft(
        name: 'note.mp3',
        mime: 'audio/mpeg',
        kind: InputKind.audio,
        bytes: <int>[1, 2, 3],
      ),
      limits: AdvancedSettings.defaults,
    );

    expect(outcome, isA<TextAttachment>());
    expect((outcome as TextAttachment).text, ' transcribed text ');
    expect(outcome.attachment.provenance, AttachmentProvenance.transcript);
    expect(transcriptions.seenName, 'note.mp3');
  });

  test('audio without a transcription port is unsupported', () async {
    const normalizer = AttachmentNormalizer();
    expect(
      () => normalizer.normalize(
        _draft(
          name: 'note.mp3',
          mime: 'audio/mpeg',
          kind: InputKind.audio,
          bytes: <int>[1],
        ),
        limits: AdvancedSettings.defaults,
      ),
      throwsA(isA<UnsupportedAttachment>()),
    );
  });

  test('an image passes through with its bytes for a vision model', () async {
    const normalizer = AttachmentNormalizer();
    final outcome = await normalizer.normalize(
      _draft(
        name: 'photo.png',
        mime: 'image/png',
        kind: InputKind.image,
        bytes: <int>[0x89, 0x50, 0x4E, 0x47],
      ),
      limits: AdvancedSettings.defaults,
      supportsVision: true,
    );

    expect(outcome, isA<ImageAttachment>());
    expect((outcome as ImageAttachment).bytes, <int>[0x89, 0x50, 0x4E, 0x47]);
    expect(outcome.attachment.kind, InputKind.image);
  });

  test(
    'a cleaned image goes to a vision model with the configured bound',
    () async {
      final transform = _FakeTransform();
      final normalizer = AttachmentNormalizer(images: transform);
      final outcome = await normalizer.normalize(
        _draft(
          name: 'photo.jpg',
          mime: 'image/jpeg',
          kind: InputKind.image,
          bytes: <int>[1, 2, 3],
        ),
        limits: AdvancedSettings.defaults,
        supportsVision: true,
      );

      expect(transform.dimension, 2048);
      expect((outcome as ImageAttachment).bytes, <int>[9, 9, 9]);
    },
  );

  test('a text-only model gets a vision description', () async {
    final describer = _FakeDescriber();
    final normalizer = AttachmentNormalizer(
      images: _FakeTransform(),
      describer: describer,
    );
    final outcome = await normalizer.normalize(
      _draft(
        name: 'photo.jpg',
        mime: 'image/jpeg',
        kind: InputKind.image,
        bytes: <int>[1, 2, 3],
      ),
      limits: AdvancedSettings.defaults,
      visionModelId: 'vision-1',
    );

    expect(outcome, isA<TextAttachment>());
    expect((outcome as TextAttachment).text, 'A whiteboard with a diagram.');
    expect(outcome.attachment.provenance, AttachmentProvenance.visionModel);
    expect(describer.seenModelId, 'vision-1');
  });

  test('an image falls back to on-device OCR', () async {
    final ocr = _FakeOcr('نص عربي');
    final normalizer = AttachmentNormalizer(images: _FakeTransform(), ocr: ocr);
    final outcome = await normalizer.normalize(
      _draft(
        name: 'scan.png',
        mime: 'image/png',
        kind: InputKind.image,
        bytes: <int>[1, 2, 3],
      ),
      limits: AdvancedSettings.defaults,
    );

    expect(outcome, isA<TextAttachment>());
    expect((outcome as TextAttachment).text, 'نص عربي');
    expect(outcome.attachment.provenance, AttachmentProvenance.ocr);
    expect(ocr.languages, 'ara+eng');
  });

  test('a text-only model with no vision fallback is refused', () async {
    final normalizer = AttachmentNormalizer(images: _FakeTransform());
    expect(
      () => normalizer.normalize(
        _draft(
          name: 'photo.jpg',
          mime: 'image/jpeg',
          kind: InputKind.image,
          bytes: <int>[1, 2, 3],
        ),
        limits: AdvancedSettings.defaults,
      ),
      throwsA(isA<UnsupportedAttachment>()),
    );
  });
}

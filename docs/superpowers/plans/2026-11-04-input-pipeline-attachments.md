# Input Pipeline 3A — Attachments: text, PDF and images

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Let the chat accept documents and images, convert them automatically to whatever the selected model can consume, persist them encrypted, and send them — with no dialog asking the user to choose a fallback.

**Scope:** text/code/CSV/JSON, PDF (text layer, then rendered pages), images (native vision or a vision fallback model), and the composer/storage plumbing they need. Voice notes, external audio, video and Tesseract OCR are **Plan 3B**; the routing seam leaves room for them without rework.

**Spec:** `docs/superpowers/specs/2026-11-04-core-rewrite-design.md` §7 (7.1–7.5), §5.1 attachments table, §8 limits.

## Global Constraints

- Android-first. Web must keep compiling; pickers degrade to "unsupported" rather than throwing.
- No UI redesign: the composer gains one attach button and a draft strip; everything else stays.
- Originals and derived text are encrypted at rest with the conversation key (`FieldCipher.sealBytes` / `sealString`).
- EXIF is stripped from every image before it leaves the app.
- Attachments are persisted exactly once with the message; streamed deltas still never touch disk.
- `useNewAiCore: false` keeps working: the old `AiService` path has no attachments and must not crash when a draft exists.
- Limits are typed fields on `AdvancedSettings` (defaults below), never new constants in widgets.
- Every task: failing test → implement → passing test → `dart format` → `flutter analyze --no-pub` → commit. No push.
- Baseline at plan start: **1171/1171 tests**, format clean **277 files**, analyze 0.

## Defaults (all clamped by `AdvancedSettings.validated()`)

| Field | Default | Range |
|---|---|---|
| `attachmentsPerMessage` | 10 | 1–20 |
| `maxAttachmentBytes` | 25 MB | 1–100 MB |
| `totalAttachmentBytes` | 50 MB | 5–200 MB |
| `textFileBytes` | 10 MB | 1–50 MB |
| `pdfOcrPages` | 10 | 1–30 |
| `imageMaxDimension` | 2048 | 512–4096 |

A hard 200 MB per-message ceiling stays in the pipeline regardless of settings.

## Review Focus

1. **Encrypted round-trip** — an attachment's bytes and derived text survive save/reload with no plaintext in the DB.
2. **EXIF** — GPS/device tags never reach the provider.
3. **Automatic routing** — a text-only model receives a description, never an `ImagePart` it cannot read.
4. **One write per answer** — attachment persistence rides the existing single terminal write.
5. **No silent drop** — an attachment whose normalization failed blocks Send with an inline error.

## Task 1: Attachment domain model

**Files:**
- Create: `lib/features/chat/domain/entities/attachment.dart`
- Modify: `lib/features/chat/domain/entities/message.dart`
- Create: `test/features/chat/domain/entities/attachment_test.dart`
- Modify: `test/features/chat/domain/entities/persistence_test.dart` (only if a pinned JSON breaks)

**Interfaces:**
```dart
enum InputKind { image, pdf, text, audio, video, file }
enum AttachmentProvenance { native, visionModel, ocr, transcript, frames }

final class Attachment {
  const Attachment({
    required this.id,
    required this.kind,
    required this.mime,
    required this.name,
    required this.sizeBytes,
    required this.sha256,
    this.derivedText,
    this.width,
    this.height,
    this.durationMs,
    this.provenance = AttachmentProvenance.native,
  });
  Map<String, Object?> toJson();
  factory Attachment.fromJson(Map<String, Object?> json);
}
```
`Message` gains `final List<Attachment> attachments;` defaulting to `const []`, included in JSON, `copyWith`, equality and `hashCode`.

- [ ] Write tests: JSON round-trip, unknown kind falls back to `file`, malformed entries are skipped, equality, and a `Message` round-trip with two attachments.
- [ ] Run `flutter test --no-pub test/features/chat/domain/entities/attachment_test.dart` → FAIL.
- [ ] Implement.
- [ ] Run tests → PASS; run the existing entity tests.
- [ ] Commit `feat(chat): add the attachment model`.

## Task 2: Attachment limits in Advanced settings

**Files:**
- Modify: `lib/core/ai/domain/advanced_settings.dart`
- Modify: `lib/features/settings/presentation/screens/advanced_settings_screen.dart`
- Modify: `lib/l10n/app_en.arb`, `lib/l10n/app_ar.arb`
- Modify: `test/core/ai/domain/advanced_settings_test.dart`
- Modify: `test/features/settings/presentation/screens/advanced_settings_screen_test.dart`

**Interfaces:** add the six fields from the table above to the model, JSON, `copyWith` and `validated()`, then six number fields in an **Attachments** section of the Advanced screen. Byte limits are shown in MB but stored in bytes.

- [ ] Write tests: defaults, JSON, every clamp, screen round-trip and an MB→bytes save.
- [ ] Run → FAIL.
- [ ] Implement model + screen + l10n, `flutter gen-l10n`.
- [ ] Run → PASS.
- [ ] Commit `feat(settings): add the attachment limits`.

## Task 3: Encrypted attachment persistence

**Files:**
- Modify: `lib/core/storage/data/database/tables.dart` (add `provenance`)
- Modify: `lib/core/storage/data/database/app_database.dart` (schema v2 + `onUpgrade`)
- Modify: `lib/features/chat/data/repositories/conversation_mapper.dart`
- Modify: `lib/features/chat/data/repositories/conversation_repository_impl.dart`
- Create: `test/core/storage/data/repositories/attachment_repository_test.dart`

**Interfaces:** `provenance` is a nullable text column; the migration adds it to existing v1 databases. The mapper seals `derivedText` with AAD `chatterbox.attachment.text.v1:<id>` and stores the original bytes in `encryptedBlob` with AAD `chatterbox.attachment.bytes.v1:<id>`. `save`/`appendMessage`/`replaceLastAssistant` write the attachment rows in the same transaction as the message.

- [ ] Write a round-trip test with an in-memory encrypted DB, plus a v1→v2 migration test.
- [ ] Run → FAIL.
- [ ] Implement schema, mapper and repository writes.
- [ ] Run `dart run build_runner build`; run the test → PASS.
- [ ] Commit `feat(storage): persist encrypted attachments`.

## Task 4: Text, code and PDF normalization

**Files:**
- Create: `lib/features/chat/domain/entities/draft_attachment.dart`
- Create: `lib/features/chat/domain/services/attachment_normalizer.dart`
- Create: `lib/features/chat/domain/ports/document_text_port.dart`
- Create: `lib/features/chat/data/documents/pdfrx_text_adapter.dart`
- Create: `test/features/chat/domain/services/attachment_normalizer_test.dart`
- Modify: `pubspec.yaml` (`pdfrx: ^2.11.0`)

**Interfaces:**
```dart
sealed class NormalizedAttachment { final Attachment attachment; final AttachmentProvenance provenance; }
final class TextAttachment extends NormalizedAttachment { final String text; }
final class ImageAttachment extends NormalizedAttachment { final Uint8List bytes; }

final class AttachmentNormalizer {
  Future<NormalizedAttachment> normalize(DraftAttachment draft, {required AdvancedSettings limits});
}
```
Text/code reads UTF-8 with a latin-1 fallback, caps at `textFileBytes`, and prefixes `File: <name>\n` plus a language hint. PDF uses `DocumentTextPort.extractText`; short/empty text reports `EmptyPdfText` so Task 7 can render pages. Unsupported binaries throw `UnsupportedAttachment` with a typed reason.

- [ ] Write tests with a fake port: UTF-8, latin-1 fallback, cap, PDF text, empty PDF, unsupported binary.
- [ ] Run → FAIL.
- [ ] Implement + the pdfrx adapter behind the port.
- [ ] Run → PASS.
- [ ] Commit `feat(chat): normalize documents for the model`.

## Task 5: Images — resize, EXIF strip, vision routing

**Files:**
- Create: `lib/features/chat/data/images/image_normalizer_io.dart`
- Create: `lib/features/chat/domain/ports/vision_describer_port.dart`
- Modify: `lib/features/chat/domain/services/attachment_normalizer.dart`
- Modify: `pubspec.yaml` (`image: ^4.3.0` moves to dependencies; `image_picker: ^1.2.4`)
- Create: `test/features/chat/domain/services/image_routing_test.dart`

**Interfaces:** the image path decodes, bakes EXIF orientation, drops all metadata, resizes the longest edge to `imageMaxDimension`, and re-encodes JPEG/PNG. If the selected model `supportsVision`, return `ImageAttachment`. Otherwise call `VisionDescriberPort.describe(bytes, prompt)` against the first catalog model with `supportsVision`; return `TextAttachment` with `provenance: visionModel`. No vision model → `NoVisionPath`.

- [ ] Write tests with a fake describer: vision model keeps bytes and has no EXIF; text model gets the description; no model throws.
- [ ] Run → FAIL.
- [ ] Implement.
- [ ] Run → PASS.
- [ ] Commit `feat(chat): route images to vision or a description`.

## Task 6: Composer and send integration

**Files:**
- Create: `lib/features/chat/presentation/providers/draft_attachment_provider.dart`
- Create: `lib/features/chat/presentation/widgets/attachment_strip.dart`
- Modify: `lib/features/chat/presentation/widgets/composer.dart`
- Modify: `lib/features/chat/presentation/screens/home_screen.dart`
- Modify: `lib/features/chat/presentation/providers/chat_provider.dart`
- Modify: `lib/app/di/app_overrides.dart`
- Modify: `lib/l10n/app_en.arb`, `lib/l10n/app_ar.arb`
- Create: `test/features/chat/presentation/widgets/attachment_composer_test.dart`

**Interfaces:** an attach button opens a bottom sheet (gallery, file). Picked files become drafts with `normalizing/ready/failed`; Send is disabled while any draft normalizes or failed. `ChatNotifier.send` takes the ready drafts, builds `AiMessage` parts (TextPart + ImagePart) for the new turn, and persists them with the message. The old path ignores drafts and still sends the text.

- [ ] Write widget/provider tests: chip states, remove, send disabled, request parts, old path unchanged.
- [ ] Run → FAIL.
- [ ] Implement + l10n.
- [ ] Run → PASS.
- [ ] Commit `feat(chat): attach files from the composer`.

## Task 7: PDF page rendering fallback

**Files:**
- Modify: `lib/features/chat/data/documents/pdfrx_text_adapter.dart`
- Create: `lib/features/chat/domain/ports/pdf_render_port.dart`
- Create: `test/features/chat/data/documents/pdf_render_test.dart`

**Interfaces:** when the text layer is shorter than 40 characters, render up to `pdfOcrPages` pages at 150 DPI (longest edge ≤ `imageMaxDimension`) and run each through the Task 5 image path. Provenance is `frames`; the derived text is concatenated in page order with `Page N:` labels.

- [ ] Write a fixture PDF test (text PDF + scanned-style PDF).
- [ ] Run → FAIL.
- [ ] Implement.
- [ ] Run → PASS.
- [ ] Commit `feat(chat): render PDF pages when the text layer is empty`.

## Task 8: Docs and close-out

- [ ] Update README (input matrix, limits, privacy), CONTRIBUTING counts and `docs/architecture/migration-log.md`.
- [ ] Full gates: format, analyze, full test, build_runner, debug APK, web.
- [ ] Commit `docs: record input pipeline 3A`.
- [ ] Record the deferred 3B items: OCR (Tesseract `ara`+`eng`), voice notes (`speech_to_text`), external audio transcription, video frames/audio, paginated attachments.

## Plan self-review

- Spec coverage: §7.1 model (Task 1), §7.2 rows text/PDF/image (Tasks 4–7), §7.3 limits (Task 2), §7.4 encryption/EXIF (Tasks 3/5), §7.5 UI (Task 6).
- Deferred and named: OCR, audio, video, pagination.
- Type consistency: `Attachment`, `DraftAttachment`, `NormalizedAttachment`, `InputKind`, `AttachmentProvenance` are defined once.

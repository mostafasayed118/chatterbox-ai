# Input Pipeline 3B — Voice, Audio, Video and Arabic OCR

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans. Steps use checkbox (`- [ ]`) syntax.

**Goal:** Complete the input matrix from spec §7.2: in-app voice notes, external audio transcription, video frames/audio, and an on-device Arabic OCR fallback when no vision model can read an image.

**Builds on:** Plan 3A (`docs/superpowers/plans/2026-11-04-input-pipeline-attachments.md`) — `AttachmentNormalizer`, `DraftAttachment`, `NormalizedAttachment`, blob store, composer drafts.

**Order:** voice → external audio → video → OCR. Each is an independent task with its own gate; stop after any task without leaving a half-wired feature.

## Status (2026-11-05)

- **Task 1 (voice notes): landed** in `b4fd6d4` — port, controller (5 tests),
  adapter, composer mic, platform permissions, docs `c45aa03`.
- **Task 2 (external audio): landed** in `b2602a8` — port, OpenAI-compatible
  multipart adapter, normalizer wiring, Advanced settings model/language, screen
  fields, docs `0037b16`.
- **Task 3 (video): landed in this wave** — `VideoFramePort` + native adapter
  uses `video_player` for the duration and `fc_native_video_thumbnail` for the
  10/50/90% frames, with temp-file cleanup; the normalizer describes each frame
  and records `frames` provenance. `videoFrames` (1–6, default 3) is an
  Advanced setting. Web returns an unsupported error.
- **Task 4 (OCR): landed in this wave** — `OcrPort` + Tesseract4Android adapter
  with bundled `ara`/`eng` traineddata; used only after vision and the vision
  fallback are unavailable; provenance `ocr`, empty result → typed unsupported.
  Web keeps the port null.
- Gates at `0037b16`: format clean **307 files**, analyze 0, full suite
  **1227/1227**, debug APK + web green.

## Global Constraints

- Android-first. Web compiles; a missing platform capability returns a typed unsupported error, never a crash.
- No new Settings screen: voice/transcription options go in Advanced settings; transcription secrets stay in secure storage only if a key is needed.
- Every conversion records `AttachmentProvenance` (`transcript`, `frames`, `ocr`).
- Limits stay typed in `AdvancedSettings`: audio minutes, video minutes/frames, OCR pages.
- Every task: failing test → implement → `dart format` → `flutter analyze --no-pub` → `flutter test` → commit. No push until the close-out task.
- Baseline at start: **1216/1216 tests**, format clean **300 files**, analyze 0.

## Task 1: In-app voice notes

**Files:**
- Add: `speech_to_text: ^7.5.0`
- Create: `lib/features/chat/domain/ports/speech_to_text_port.dart`
- Create: `lib/features/chat/data/voice/speech_to_text_adapter.dart`
- Create: `lib/features/chat/presentation/providers/voice_input_controller.dart`
- Modify: `lib/app/di/app_overrides.dart` (override the port on native)
- Modify: `lib/features/chat/presentation/widgets/composer.dart` (mic button + listening state)
- Modify: `android/app/src/main/AndroidManifest.xml` (`RECORD_AUDIO`)
- Modify: `ios/Runner/Info.plist` (`NSMicrophoneUsageDescription`, `NSSpeechRecognitionUsageDescription`)
- Modify: l10n + tests

**Interfaces:**
```dart
abstract interface class SpeechToTextPort {
  Future<bool> initialize();
  Future<void> listen({required String localeId, required void Function(String text, bool isFinal) onResult});
  Future<void> stop();
}

final class VoiceInputController {
  VoiceInputController({required SpeechToTextPort port, required TextEditingController text, required String localeId});
  bool get isListening;
  Future<bool> start();
  Future<void> stop();
}
```
`start` initializes once, refuses with false when permission/engine is unavailable, keeps the pre-dictation text and appends results; a final result stops the session. `stop` is idempotent.

- [ ] Write controller tests with a fake port: partials append, final stops, permission false leaves text untouched, stop is idempotent, an error resets state.
- [ ] Run → FAIL; implement port/controller; run → PASS.
- [ ] Add the adapter and composer mic button; add l10n `voiceStart`, `voiceStop`, `voiceUnavailable`, `voicePermissionDenied`.
- [ ] Widget test: mic toggles and the listening label appears.
- [ ] Commit `feat(chat): add in-app voice notes`.

## Task 2: External audio transcription

**Files:**
- Create: `lib/features/chat/domain/ports/audio_transcription_port.dart`
- Create: `lib/features/chat/data/audio/openai_audio_transcription_adapter.dart`
- Modify: `AdvancedSettings` (transcription model, language; base URL/key reused from the provider config)
- Modify: `AttachmentNormalizer` (audio → transcript, cap by duration/size)
- Modify: Advanced screen + l10n
- Tests with a fake HTTP client and a fake port

**Interfaces:** multipart `POST /audio/transcriptions` with `file`, `model`, optional `language`; 2xx JSON `{text}`; non-2xx maps to a typed `AudioTranscriptionFailure`. Audio longer than `audioMaxMinutes` is refused before upload. If unconfigured, a clear error (never a silent drop).

- [ ] Write tests: success, non-2xx, malformed body, oversize refusal, unconfigured.
- [ ] Run → FAIL; implement; run → PASS.
- [ ] Commit `feat(chat): transcribe external audio`.

## Task 3: Video frames (and audio when available)

**Files:**
- Add: `fc_native_video_thumbnail` (or a maintained equivalent verified against Flutter 3.47)
- Create: `lib/features/chat/domain/ports/video_frame_port.dart`
- Create: `lib/features/chat/data/video/video_frame_adapter.dart`
- Modify: `AttachmentNormalizer` (3 frames at 10/50/90% → image path; concatenate descriptions with `Frame N:`)
- Modify: `AdvancedSettings` (`videoMaxMinutes`, `videoFrames`) + screen
- Tests with a fake frame port

**Interfaces:** `Future<List<Uint8List>> extractFrames(path/bytes, {required int count, required int maxDimension})`; a failure or unsupported platform returns a typed error. Audio extraction is deferred if no maintained extractor is available; the notice says frames only.

- [ ] Write tests: frame count, labels, unsupported, cap.
- [ ] Run → FAIL; implement; run → PASS.
- [ ] Commit `feat(chat): send video frames`.

## Task 4: Arabic OCR fallback

**Files:**
- Add: `flutter_tesseract_ocr` + `assets/tessdata/ara.traineddata`, `eng.traineddata`
- Create: `lib/features/chat/domain/ports/ocr_port.dart`
- Create: `lib/features/chat/data/ocr/tesseract_ocr_adapter.dart`
- Modify: `AttachmentNormalizer` (vision → describe → OCR → typed error)
- Modify: `pubspec.yaml` assets; `AdvancedSettings` OCR language toggle
- Tests with a fake OCR port (the native engine is device-verified, not unit-tested)

**Interfaces:** `Future<String> recognize(Uint8List image, {required String languages})`; empty text falls through to the typed "no OCR text and no vision model" error. The traineddata files ship with the app and are loaded from assets.

- [ ] Write tests with a fake port: OCR used only when no vision path, provenance `ocr`, empty → error.
- [ ] Run → FAIL; implement adapter + assets; run → PASS.
- [ ] Device check: an Arabic screenshot produces Arabic text.
- [ ] Commit `feat(chat): add Arabic OCR fallback`.

## Task 5: Docs and close-out

- [ ] Update README input matrix and privacy (which path is on-device vs remote).
- [ ] Update CONTRIBUTING counts and `docs/architecture/migration-log.md`.
- [ ] Full gates: format, analyze, full test, build_runner, debug APK, web.
- [ ] Commit `docs: record input pipeline 3B`; push on the owner's GO.

## Deferred

- Video audio-track extraction (ffmpeg) unless a maintained package is verified.
- Paginated conversation UI.
- Phase 5 removal of the old `AiService` path.

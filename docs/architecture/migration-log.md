# Layered restructure — migration log

Baseline (2026-10-28, HEAD after Task 1 at `41230ad`):

| Gate | Result |
|---|---|
| `flutter analyze --no-pub` | 0 issues |
| `flutter test --no-pub` | 942 passed |
| `dart format --output=none --set-exit-if-changed lib test` | clean |

| Wave | Commit | Analyze | Tests | Allow-list rows | Notes |
|---|---|---|---|---|---|
| W0 | `41230ad` + `187b87f` | 0 | 942 | 0 | harness + baseline; the log itself is the docs-only `187b87f` |
| W1 | `1ed302f`..`c393eec` | 0 | 942 | 4 | theme/colors -> `core/presentation/theme`; crypto -> `core/data/crypto`; key store split into port + adapters; provider declarations -> `core/presentation/providers`; `conversationCipherProvider` -> `app/di`; `keyPreferencesProvider` is a throwing port installed by boot |
| W2 | `2f4aea6` + `fd308c1` | 0 | 942 | 4 | `core/ai` -> domain/data/presentation; `api_config` -> domain; `aiServiceFactoryProvider` overridden in `app/di/app_overrides.dart`; the `export base_url` hack is gone |
| W3 | `beb787b`..`4ffacd4` | 0 | 943 | 8 pairs / 3 importers | chat entities/data/domain/presentation; the key guard test is the +1; `ConversationService` + `ConversationWriter` + `ChatState` + `ChatHistoryWindow` are domain; `ChatMigrationTile` is injected at the app root so settings never imports chat |
| W4 | `a359c26` + `fa04d8e` | 0 | 945 | 0 | notifications split (reminder-key guard is the +1); recovery split with one shared dialog (dialog guard is the +1); web gate -> `app/shell`; `ConversationKeyVerifier` removes chat key names from recovery; allow-list empty |
| W5 | `e3298ab` + `37d7bcb` + `47c0620` | 0 | 946 | 0 | auth/settings -> presentation; boot split into `app/bootstrap` + `app/shell` (composition-root test is the +1, and the pre-existing boot<->gate cycle is gone); listeners/routing grouped |
| W6 | `07e78ec` + this commit | 0 | 946 | 0 (file deleted) | test tree mirrored then the allow-list deleted: `findViolations(graph)` is the only form and the harness has no exemption path; README `## Project structure` checked against `git ls-files lib` (43 tracked dirs, 0 unrepresented, 0 aspirational nodes); CONTRIBUTING gains the boundary test in the gate list plus the layer rule; stale `app/routes.dart` rewritten to `app/routing/routes.dart` in README/CONTRIBUTING/RECOVERY_PLAN; no `lib/` change |

**Final state at W6:** `flutter analyze --no-pub` 0 issues, `flutter test --no-pub`
**946 passed**, `dart format --output=none --set-exit-if-changed lib test` clean
over 200 files. That is **+4 against the 942 baseline** (W3 key guard +1, W4
reminder-key and shared-dialog guards +2, W5 composition-root guard +1), and **0
against W5** — W6 swapped one harness test for the no-exemption test instead of
deleting coverage. No existing test was skipped or removed.

## Core rewrite — Phases 0–2 (branch `rewrite/core`)

- **Baseline:** `b845e99` (after the rewrite plan), **1027 tests**.
- **Commits:** `0360ab5` (workspace ignore) through `a5ddd30` (review close-out);
  the phase commits are `e9efe4c` … `7e16903`.
- **Spec:** `docs/superpowers/specs/2026-11-04-core-rewrite-design.md`.
- **Plan:** `docs/superpowers/plans/2026-11-04-core-rewrite-foundation-ai-storage.md`.

**Landed**

- Drift/SQLite schema, generated code and CI generated-code gate.
- Per-field AES-256-GCM (`FieldCipher`) with per-row AAD.
- Encrypted paginated repository, summary pages and typed storage failures.
- One-shot SharedPreferences → Drift migration with SHA-256 verification,
  encrypted `legacy_backup` and metadata hashes.
- Boot bridge: `RepositoryConversationStore` keeps the pre-rewrite chat
  controller working on top of the repository; `useNewStorage` is on by default
  for native builds, web keeps the prefs store.
- New AI core: `AiGateway`, typed errors, SSE parser, retry/`Retry-After`,
  context budget, model catalog and parity harness; `useNewAiCore` is on, but
  the chat controller still consumes the legacy `AiService` until Phase 4.

**Measured gates at close-out**

| Gate | Result |
|---|---|
| `dart format --output=none --set-exit-if-changed lib test` | clean, 260 files |
| `flutter analyze --no-pub` | 0 issues |
| `flutter test --no-pub` | **1131/1131 passed** (+104 over baseline) |
| `dart run build_runner build` + `git diff --exit-code` | no generated diff |
| `flutter build apk --debug --no-pub` | success |
| `flutter build web --no-pub` | success |
| `test/architecture/layer_boundaries_test.dart` | passes |

**Review fix pass**

The independent branch review found two live Critical defects and several
Important ones. Fixed with regression tests:

- **C1 delete resurrection** — the boot bridge now deletes repository rows that
  are absent from the in-memory list (`RepositoryConversationStore.saveAll`),
  so a deleted chat stays deleted after restart.
- **C2 silent key replacement** — boot now counts Drift rows before resolving a
  missing key, validates the key against the first stored title/message, refuses
  to map failed decryption to `''`, and writes a `chat.key_check` envelope before
  deleting the legacy keys. A lost or wrong key now fails boot instead of
  blanking every thread.
- **Migration visibility and shadowing** — a failed migration now closes the DB
  and surfaces a retryable startup error instead of silently falling back to
  prefs; tombstoned threads are not imported; a message dropped by the parser is
  detected by a raw-count check; backups purge after three successful launches
  and on clear.
- **AI wire correctness** — cross-origin redirects are refused, `User-Agent` and
  `stream_options.include_usage` are sent, non-streaming responses are size-
  capped, and streaming retries emit a `retrying` notice.
- **Schema** — added the `conversations(updated_at)` and
  `attachments(message_id)` indexes; page ordering now includes `id` as a tie
  breaker.

**Deferred by ruling**

- Paginated conversation UI: the old controller needs the full list, so the boot
  bridge loads all threads. Lazy page UI and message-level paging move to the
  Phase-4 plan.
- Chat controller migration from `AiService` to `AiGateway`, the input pipeline
  (images/PDF/text/audio/video), and the Advanced settings screen are separate
  plans (spec §10).
- The synchronous bounded search in the repository can move to a worker isolate
  if the Phase-4 performance gate shows jank.

## Phase 4 — chat on the gateway + Advanced settings (2026-11-04)

**Landed**

- `ChatNotifier` sends every turn through `AiGateway` when the flag is on: the
  system prompt becomes a leading `system` message, the transcript is trimmed by
  `planContext` with the saved policy/budget, and `AiOptions` carries the saved
  max tokens, temperature, top-p, seed and stop sequences. The old `AiService`
  call stays byte-for-byte for the flag-off path.
- `ChatTurnRunner.runGateway` maps gateway events to the existing transcript:
  deltas, reasoning, `content_filter`, truncated streams, retry/error notices,
  and one persistence write at the terminal event.
- `AdvancedSettings` (model + notifier + Drift/prefs repository) persists:
  context policy/budget, max tokens, temperature, top-p, seed, stop, timeout,
  retries, message/system-prompt caps and the trim notice. `aiGatewayProvider`
  builds `RiverEngine` with the saved retry policy and request timeout.
- The Advanced settings screen is reachable from Settings. The legacy
  512–4096 answer-length dropdown is hidden while the gateway is active so no
  visible control is a no-op.
- Message and system-prompt caps follow Advanced settings (defaults 1,000,000
  and 200,000); the 8,000/4,000 values remain only as flag-off/fallback bounds.
- New chat error codes `outOfCredits`, `timeout`, `contextLength` and
  `contentFilter` have English and Arabic copy.

**Gates**

| Command | Result |
|---|---|
| `dart format --output=none --set-exit-if-changed lib test` | clean (277 files) |
| `flutter analyze --no-pub` | 0 issues |
| `flutter test --no-pub` | 1171/1171 pass |
| `dart run build_runner build` + `git diff --exit-code` | no generated diff |
| `flutter build apk --debug --no-pub` | success |
| `flutter build web --no-pub` | success |

**Deferred**

- Multimodal input pipeline (images, PDFs, text/code, in-app voice, external
  audio, video) — next plan.
- Paginated conversation UI and lazy message paging.
- Phase 5: remove `AiService`, `ChatHistoryWindow`, `MaxTokensNotifier` and the
  flag-off branches once rollback is no longer needed.

## Plan 3A — attachments: text, PDF and images (2026-11-05)

**Landed**

- `Attachment` + `InputKind` + `provenance` on the chat `Message`, with
  backwards-compatible JSON; the Drift `attachments` table gained `provenance`
  and a v1→v2 migration.
- Encrypted attachment rows: the derived text is sealed with
  `chatterbox.attachment.text.v1:<id>` and the original path is stored in
  `encryptedPath`. Full-conversation saves preserve the rows.
- `AttachmentNormalizer`: UTF-8 with latin-1 fallback, language hints, NUL-binary
  rejection, text-file cap, PDF text via `pdfrx`, scanned-PDF page rendering with
  per-page descriptions, and image routing (native vision or a vision-model
  description).
- Composer: attach button (gallery/file), draft strip with
  normalizing/ready/failed states and remove, Send disabled until every draft is
  ready, and image/text parts added to the gateway request. The old `AiService`
  path ignores attachments.
- Advanced settings: attachments per message, per-file/total/text MB limits, PDF
  page count and image dimension.
- `pdfrxFlutterInitialize()` runs once in `main.dart`; `file_picker`,
  `image_picker`, `image` and `path_provider` are runtime dependencies.
- Encrypted originals: image bytes are sealed with the conversation key
  (`chatterbox.attachment.bytes.v1:<id>`) and written to an app-private
  `attachments/` directory; the path is stored in the DB and the newest image
  turns are re-read and re-sent after a reload. `path_provider` is the only
  platform dependency; web returns no store and keeps the in-memory path.
- Orphan cleanup: the repository collects the blob paths of a conversation
  before deleting it, deleting a whole history, or saving a transcript that
  dropped a message, then removes the files after the DB transaction commits.

**Review pass (2026-11-05)**

- Draft lifecycle: removing or clearing an unsent draft now deletes its encrypted
  blob; a draft removed while its blob was being written deletes the file after
  the write; a sent message keeps its blobs (`clear(deleteBlobs: false)`).
- Limits: the composer now enforces the per-message attachment count and total
  bytes, not only the per-file cap, with distinct inline errors.
- Vision: an empty description from the fallback model fails the draft instead
  of sending an empty turn.
- Sending: draft chips clear when the send starts, not after the answer.
- Repository: conversation delete/clear removes blobs after the DB commit and
  never on a failed delete; a save that drops a message removes that blob.
- Picker: a file with no bytes is reported instead of being silently ignored;
  `file_picker` now returns a path/XFile and the size is checked against
  `maxAttachmentBytes` before any bytes are read, so an oversized file is shown
  as a failed chip instead of being loaded into memory.
- Sent bubble: a user turn lists its attachments as icon chips with a localized
  conversion provenance (described, OCR, transcript, pages); the chip stacks its
  label instead of overflowing at 320dp and a 2.0 text scale.

**Deferred (Plan 3B / follow-up)**

- External audio transcription, video frames/audio.
- Tesseract Arabic OCR (`ara` + `eng`).
- Paginated attachment loading.

**Gates**

| Command | Result |
|---|---|
| `dart format --output=none --set-exit-if-changed lib test` | clean (300 files) |
| `flutter analyze --no-pub` | 0 issues |
| `flutter test --no-pub` | 1216/1216 pass |
| `dart run build_runner build` + `git diff --exit-code` | only the expected desktop plugin registrants, committed |
| `flutter build apk --debug --no-pub` | success |
| `flutter build web --no-pub` | success |

## Plan 3B — voice notes (2026-11-05)

**Landed**

- `SpeechToTextPort` + `VoiceInputController`: on-device dictation appends
  partial results to the composer, keeps the pre-dictation text, stops on a
  final result, and is idempotent.
- `SpeechToTextAdapter` (Android/iOS) installed behind
  `CoreFlags.useNewAiCore && !kIsWeb`; web keeps the provider null and shows a
  clear "unavailable" message instead of a dead button.
- Composer microphone toggles listening state; `RECORD_AUDIO` plus the Android
  11 `RecognitionService` query are declared, and iOS carries both usage strings.
- The mic only requests permission when tapped.
- External audio: `AudioTranscriptionPort` + OpenAI-compatible multipart
  `/audio/transcriptions` adapter (120 s timeout, typed failures), wired into
  `AttachmentNormalizer` with `transcript` provenance. Model and language are
  typed Advanced settings (defaults `whisper-1` / `ar`) with screen fields; the
  chat base URL and key are reused. Audio without the port reports a clear
  unsupported error.
- Video: `VideoFramePort` + native adapter (`video_player` duration +
  `fc_native_video_thumbnail` frames at 10/50/90%, temp file cleanup), wired into
  the normalizer as described frames with `frames` provenance. `videoFrames`
  (1–6, default 3) lives in Advanced settings; web keeps the port null and
  reports unsupported.
- OCR: `OcrPort` + Tesseract4Android adapter with bundled `ara`/`eng`
  traineddata (copied to app documents on first use), used only when the model
  has no vision path and no vision fallback is available. Provenance is `ocr`;
  an empty result falls through to the typed unsupported error. Web keeps the
  port null.

**Gates**

| Command | Result |
|---|---|
| `dart format --output=none --set-exit-if-changed lib test` | clean (315 files) |
| `flutter analyze --no-pub` | 0 issues |
| `flutter test --no-pub` | 1231/1231 pass |
| `flutter build apk --debug --no-pub` | success |
| `flutter build web --no-pub` | success |

**Still deferred:** paginated UI, Phase 5 cleanup.

## Phase 5 — remove the pre-rewrite AI path (2026-11-05)

**Landed**

- Test harness first: `FakeAiGateway` replaced `FakeAiService` across the chat,
  settings, app and UI suites, and the shared container/harness install it by
  default. Model discovery moved to `AiGateway.listModels`, including the
  picker's `AiErrorKind.notConfigured` branch.
- The gateway became unconditional: `CoreFlags.useNewAiCore` and the
  `ChatNotifier` legacy branch are gone, and `appOverrides()` always installs
  the engine, normalizer, blob store and speech adapter.
- Deleted `AiService`, `RiverAiService`, `sse_protocol`, `sse_pump`,
  `ChatHistoryWindow`, `MaxTokensNotifier`, `aiServiceProvider`,
  `aiServiceFactoryProvider`, `ChatTurnRunner.run`, `StreamCapture` and the
  512–4096 answer-length dropdown with its ARB keys. `AiReply` moved to
  `ai_reply.dart`; `HttpErrorMapper` keeps only the shared sanitizer/reader.
- 91 declared legacy-only tests were deleted with the removed path (the suite
  count drop below is larger because table-driven tests expand), and the 5
  legacy `HttpErrorMapper` cases plus the 2 `aiServiceProvider` cases were
  removed. Apart from the intended move of the output budget to
  AdvancedSettings (the provider test now asserts that default instead of the
  legacy 1024), no surviving test was changed to accept different behavior.

**Gates**

| Command | Result |
|---|---|
| `dart format --output=none --set-exit-if-changed lib test` | clean (299 files) |
| `flutter analyze --no-pub` | 0 issues |
| `flutter test --no-pub` | 1080/1080 pass |
| `dart run build_runner build` + `git status` | no tracked generated diff |
| `flutter build apk --debug --no-pub` | success |
| `flutter build web --no-pub` | success (`build/web/index.html` written) |

**Post-review:** keyless `listModels`/`complete`/`stream` now fail closed with
`AiErrorKind.notConfigured` before any request, and focused tests pin the idle
timeout, the 8 MiB response cap and the 4M-character cap.

**Next:** the Chats list loads 30 summaries at a time from the encrypted
repository on the Drift path and refreshes after create/rename/delete. Boot
now carries summaries plus only the active transcript; opening a thread hydrates
it, persistence writes hydrated threads only, rename hydrates before writing,
and delete is explicit. Search and export use the repository, so unopened
threads stay searchable/exportable without being held in memory. The active
thread loads the newest 100 messages; scrolling to the top pages older turns
in, and sending/regenerating/editing hydrates the full transcript first.
Renaming a partially loaded thread uses the title-only repository update so
older messages are never rewritten.

**Lazy controller close-out (2026-11-05):** plan complete. Gates at the final
tip: `dart format` clean (**305 files**), `flutter analyze` 0, full suite
**1104/1104**, `build_runner` no tracked generated diff, debug APK and web
builds succeed. The final review caught one critical write boundary: a
partially loaded window must never be saved as the whole thread. Persistence
now excludes `_hasEarlier` threads, and a 250-message regression test proves an
unrelated write leaves the stored transcript intact. Body-search hits carry
their timestamp, so they keep their newest-first position too.

## CI and platform close-out (2026-11-05)

- The widget-test font is committed under `test/assets/fonts` (Roboto,
  Apache-2.0), so fit tests no longer depend on the runner's Flutter artifact
  cache; the SDK copy remains a fallback.
- macOS deployment target is 13.0 because `fc_native_video_thumbnail` requires
  it. `video_player_avfoundation` is pinned to 2.11.1: 2.12.x's Swift
  `AVFactory` fails on Xcode 16.4 with `extra argument 'isolation'`.
- CI builds the debug APK and AAB for `android-arm64` only; the universal
  debug APK (all ABIs plus Tesseract/NDK natives) exhausts the GitHub runner
  disk. Local release builds still carry every ABI.



# Core rewrite — design

- **Status:** approved in chat (2026-11-04), awaiting spec review
- **Date:** 2026-11-04
- **Scope:** `lib/` and `test/` (plus this doc and the phase-5 README updates). Android-first; the existing UI, theme, routing and l10n are kept.
- **Decision:** clean-room rewrite of the core layers behind ports, delivered as a strangler with feature flags. Drift/SQLite replaces SharedPreferences. A real input pipeline replaces text-only turns. The old layers stay until parity, then are deleted.

## 1. Context

The app is a working Flutter chat client. The 2026-10-29 audit found that the current core is deliberately conservative for a public store build:

- One 60 s HTTP budget and a 60 s per-SSE-event idle timeout, no total deadline (`lib/core/ai/data/river/river_ai_service.dart:37`, `lib/core/ai/data/river/sse_pump.dart:129-140`).
- Output token budget fixed to `512/1024/2048/4096` (`lib/core/ai/presentation/providers/max_tokens_provider.dart:17`).
- The request sends at most **40 messages / 24,000 chars**, silently dropping the oldest (`lib/features/chat/domain/services/chat_history_window.dart:8-9`). The system prompt (max 4,000 chars) is not counted (`lib/core/ai/presentation/providers/system_prompt_provider.dart:15`).
- A user turn is capped at 8,000 chars (`lib/features/chat/domain/entities/message.dart:8`).
- Responses are capped at 256 K chars / 512 KB (`lib/core/ai/data/river/sse_protocol.dart:10,13`).
- No automatic retries and no `Retry-After` handling (`lib/core/ai/data/river/http_error_mapper.dart:160`); 402 is reported as `invalidRequest` (`:165`); `content_filter` is not handled (`lib/features/chat/presentation/providers/chat_turn_runner.dart:132-141`).
- All conversations are loaded and decoded at boot (`lib/features/chat/data/datasources/prefs_conversation_store.dart:114-129`, `lib/app/bootstrap/bootstrap.dart:186-212`); there is no pagination (`lib/features/chat/domain/ports/conversation_store.dart:42-46`).
- The app has no attachments, no sampling controls, and no model-capability routing. `supportsVision` is metadata only (`lib/core/ai/domain/ai_model.dart:52-57`).
- The current architecture is already feature-sliced Clean Architecture with an enforced boundary test (`docs/architecture/2026-10-28-layered-architecture-design.md`, `test/architecture/layer_boundaries_test.dart`). The rewrite preserves that shape; it replaces the implementations inside it.

The owner uses the app personally on Android. Arbitrary caps that exist for store safety are friction, and the SharedPreferences store will not scale. The goal is a personal "no artificial limits" build without weakening the key handling, encryption-at-rest, or HTTPS policy.

## 2. Goals

1. Remove every app-imposed cap that is not required by the provider or the OS: message length, system prompt length, history window, token enum, timeout, response size, conversation count.
2. Make the remaining provider limits survivable: retry, `Retry-After`, adaptive context, `context_length_exceeded` recovery, partial-answer preservation, 402/quota classification, `content_filter` labelling.
3. Replace the preference store with Drift/SQLite: lazy conversation pages, per-thread loads, one-transaction writes, search on demand, and a lossless migration of every legacy thread.
4. Add a real input pipeline: images, PDFs (text and scanned), text/code files, in-app voice notes, external audio, and video. If the selected model cannot consume a type, the pipeline normalizes it automatically (vision model, OCR, transcription, frame extraction). It never asks the user to choose a fallback.
5. Give the owner full control from an Advanced settings screen: context policy/budget, max tokens, temperature, top-p, seed, stop, timeout, retries, attachment limits, fallback model, transcription endpoint.
6. Keep the existing UI, design system, Arabic/English RTL, onboarding, recovery-code flow and notification feature unchanged in look and navigation.
7. Preserve the current gate discipline: `dart format`, `flutter analyze`, `flutter test`, the architecture boundary test, and a new generated-code check.

## 3. Non-goals

- **No UI redesign.** The screens, widgets, theme, tokens, l10n keys and routes stay. Presentation may be rewired to new providers, but the visual result must be unchanged at the default settings.
- **No server/proxy rewrite.** `server/` keeps its current Worker, limits and deployment. The app can still point at it via the base URL.
- **No store-release work.** App id, Apple team, signing, screenshots and store listings are out of scope.
- **No iOS/Web/desktop feature parity work.** The code must keep compiling where it already does, but Android is the only target that is built and verified in this rewrite. Web-specific encryption gates remain untouched unless a shared interface forces a compile fix.
- **No provider-account changes.** River plan limits, credit balance and model availability are external. The app can only classify and recover from them.
- **No deletion of the old layers before Phase 5.** The strangler keeps them behind flags.

## 4. Target architecture

The existing feature-sliced Clean Architecture and its dependency rules stay. New modules:

```
lib/
├── app/
│   ├── di/                      # flags + port-to-adapter wiring
│   ├── bootstrap/               # boot, DB open, migration gate
│   └── ...
├── core/
│   ├── ai/
│   │   ├── domain/              # AiRequest, AiMessage, AiPart, AiOptions,
│   │   │                        # AiEvent, AiError, AiModel, AiService port
│   │   ├── data/river/          # RiverClient, SSE decoder, retry policy,
│   │   │                        # error mapper, request/response mapper
│   │   └── presentation/        # providers for the new port
│   ├── storage/
│   │   ├── domain/              # ConversationRepository, MessageRepository,
│   │   │                        # AttachmentRepository, SettingsRepository,
│   │   │                        # FieldCipher, MigrationService ports
│   │   ├── data/                # Drift database, DAOs, encryption, migration
│   │   └── presentation/        # providers
│   ├── inputs/
│   │   ├── domain/              # Attachment, InputKind, NormalizationResult,
│   │   │                        # OcrPort, TranscriberPort, FrameExtractorPort,
│   │   │                        # AudioExtractorPort, FileReaderPort
│   │   ├── data/                # Android adapters + orchestrator
│   │   └── presentation/        # attachment picker/chips (shared UI)
│   └── ...
├── features/
│   ├── chat/
│   │   ├── domain/              # entities + use cases:
│   │   │                        # LoadConversationPage, OpenConversation,
│   │   │                        # SendTurn, Regenerate, EditLastUserTurn,
│   │   │                        # DeleteConversation, SearchConversations,
│   │   │                        # LoadEarlierMessages, ExportConversation
│   │   ├── data/                # repository implementation
│   │   └── presentation/        # existing screens/widgets, rewired
│   └── settings/                # Advanced settings UI + typed settings
└── ...
```

Dependency rules remain R1–R9 from the 2026-10-28 spec. New rules:

| Rule | Statement |
|---|---|
| **R10** | `core/inputs/domain` may import only `dart:*`, `core/domain`, `core/ai/domain`, and `flutter/foundation`. No plugin, no Drift, no Riverpod. |
| **R11** | Normalizers never call `AiService` directly. They return text/parts; the chat use case decides how to send them. The only exception is the explicit `VisionDescriber` port, which wraps a bounded one-shot AI call. |
| **R12** | `core/storage/data` may import `drift`, `sqlite3`, `path_provider` and `crypto`; it may not import `flutter/material`, `flutter_riverpod`, or any `features/**`. |

### 4.1 Feature flags

`CoreFlags` in `app/di` (compile-time `--dart-define` plus a debug override in prefs):

| Flag | Default | Meaning |
|---|---|---|
| `useNewAiCore` | `false` | New `RiverClient`/retry/context/error path; old service is the fallback. |
| `useNewStorage` | `false` | Drift repository + migration; old prefs store is the fallback. |
| `useNewInputs` | `false` | Attachment composer + normalizer. |
| `useAdvancedSettings` | `false` | New Advanced screen. |

Flags are read once in `app/di` and passed as constructor choices. With all flags off, behaviour and UI must be byte-identical to the current build; the existing test suite is the proof.

## 5. Storage design

### 5.1 Schema (Drift)

```sql
CREATE TABLE conversations (
  id              TEXT PRIMARY KEY,
  title_cipher    TEXT NOT NULL,
  created_at      INTEGER NOT NULL,
  updated_at      INTEGER NOT NULL,
  message_count   INTEGER NOT NULL DEFAULT 0,
  model_id        TEXT,
  system_cipher   TEXT,
  schema_version  INTEGER NOT NULL DEFAULT 1
);
CREATE INDEX idx_conversations_updated_at
  ON conversations(updated_at DESC);

CREATE TABLE messages (
  id                 TEXT PRIMARY KEY,          -- UUID v4
  conversation_id    TEXT NOT NULL REFERENCES conversations(id) ON DELETE CASCADE,
  seq                INTEGER NOT NULL,
  role               TEXT NOT NULL,             -- user | assistant
  text_cipher        TEXT NOT NULL,
  reasoning_cipher   TEXT,
  error_code         TEXT,
  finish_reason      TEXT,
  prompt_tokens      INTEGER,
  completion_tokens  INTEGER,
  truncated          INTEGER NOT NULL DEFAULT 0,
  created_at         INTEGER NOT NULL,
  UNIQUE(conversation_id, seq)
);
CREATE INDEX idx_messages_conversation_seq
  ON messages(conversation_id, seq);

CREATE TABLE attachments (
  id                    TEXT PRIMARY KEY,      -- UUID v4
  message_id            TEXT NOT NULL REFERENCES messages(id) ON DELETE CASCADE,
  kind                  TEXT NOT NULL,          -- image | pdf | text | audio | video | file
  mime                  TEXT NOT NULL,
  name                  TEXT NOT NULL,
  size_bytes            INTEGER NOT NULL,
  encrypted_path        TEXT,                   -- encrypted file in app-private dir
  encrypted_blob        BLOB,                   -- small files only
  encrypted_derived     TEXT,                   -- OCR/transcript/description
  width                 INTEGER,
  height                INTEGER,
  duration_ms           INTEGER,
  sha256                TEXT NOT NULL
);
CREATE INDEX idx_attachments_message ON attachments(message_id);

CREATE TABLE settings (
  key    TEXT PRIMARY KEY,
  value  TEXT NOT NULL                          -- JSON-encoded typed value
);

CREATE TABLE meta (
  key    TEXT PRIMARY KEY,
  value  TEXT NOT NULL
);

CREATE TABLE legacy_backup (
  id          TEXT PRIMARY KEY,
  payload     TEXT NOT NULL,                    -- encrypted old prefs JSON
  created_at  INTEGER NOT NULL
);
```

`message_count` is maintained in the same transaction as message insert/delete. `seq` is per conversation, monotonic, starting at 1.

### 5.2 Encryption

- Reuse the existing AES-256-GCM `ConversationCipher` key (`chat.encryption_key` in secure storage) and envelope format. Add a `FieldCipher` that seals/unseals a UTF-8 string or bytes with a per-field AAD:
  - `chatterbox.title.v1:<conversationId>`
  - `chatterbox.message.text.v1:<messageId>`
  - `chatterbox.message.reasoning.v1:<messageId>`
  - `chatterbox.attachment.derived.v1:<attachmentId>`
  - `chatterbox.file.v1:<attachmentId>`
- AAD binds ciphertext to its row, so swapping two rows fails authentication.
- Files: encrypted with a 32-byte random nonce, 128-bit tag and a 16-byte magic header; stored under `<appSupport>/attachments/<id>.enc`. Decrypted media is written to a temp cache directory and deleted on app pause/exit; thumbnails stay in memory only.
- Titles are encrypted. The conversation list decrypts only the 30 titles in the current page.
- Search decrypts candidate rows on demand in a background isolate; no plaintext index is persisted.

### 5.3 Repository contracts

```dart
abstract interface class ConversationRepository {
  Future<ConversationPage> loadPage({int limit = 30, int offset = 0});
  Future<Conversation?> load(String id);
  Future<MessagePage> loadMessages(String id, {int limit = 100, int offset = 0});
  Future<MessagePage> loadEarlier(String id, {required int beforeSeq, int limit = 100});
  Future<void> save(Conversation conversation);
  Future<void> appendMessage(String conversationId, Message message);
  Future<void> replaceLastAssistant(String conversationId, Message message);
  Future<void> delete(String id);
  Future<void> clear();
  Future<String?> loadActiveId();
  Future<void> saveActiveId(String? id);
  Future<List<ConversationSummary>> searchTitles(String query, {int limit = 50});
  Future<List<SearchHit>> searchMessages(String query, {int limit = 50});
}
```

- `ConversationPage` = `(items, total, hasMore)`; each item is a `ConversationSummary` with decrypted title, updated time, message count, model id.
- `loadPage` orders by `updated_at DESC` and does not touch `messages`.
- `loadMessages` returns the newest `limit` messages; `loadEarlier` walks `seq` backwards.
- `save` is an upsert inside a transaction. `appendMessage` increments `message_count` and `updated_at`.
- Titles are encrypted, so there is no SQL `LIKE`. `searchTitles` decrypts titles in a worker isolate over the configured scope (`last100`, `last500` default, or `all`), newest first, and stops at `limit`. `searchMessages` decrypts message text on demand in the same worker and stops at `limit`. No plaintext index is persisted.
- Writes return a typed `StorageFailure` instead of a bare `false`.

### 5.4 Legacy migration

`LegacyMigrationService` runs at boot **before** the first chat frame, behind `useNewStorage`:

1. Read `chat.conversations` (legacy array) if present; read every `chat.conversation.<id>` and the id index.
2. For each thread: parse JSON, verify/decrypt the v2 envelope, insert into Drift in a single transaction per batch (50 threads).
3. Preserve `activeId` in `meta.active_conversation_id`.
4. Compute a SHA-256 of each plaintext payload and store it in `meta` for verification.
5. Re-read a sample (at least 3 threads or 10%) and compare the hash and message count.
6. Write the raw old payloads to `legacy_backup` (encrypted) before deleting any prefs key.
7. Delete the old prefs keys only after all threads verify. Set `meta.schema_migrated=1`.
8. On any failure: roll back the current batch, keep all old keys, set `migration_state=failed` and show a retry banner in Settings. The old store remains the active source until the migration succeeds.
9. Keep `legacy_backup` until three successful launches with the new store, then purge it automatically. A "Delete backup now" action exists in Advanced → Storage.

The migration is idempotent: a partially migrated id is skipped if the same hash already exists in Drift.

### 5.5 Test database

- Drift's `NativeDatabase.memory()` for unit/integration tests.
- On Windows, `sqlite3` opens `winsqlite3.dll` via `open.overrideFor(OperatingSystem.windows, ...)` in the test bootstrap. On CI Ubuntu, `libsqlite3` is available; if not, the workflow installs `libsqlite3-dev`.
- Production uses `drift_flutter` (`driftDatabase(name: 'chatterbox')`) so the DB lands in the app support directory.
- **Web keeps compiling.** Drift on web needs WASM/worker assets, which are out of scope. `app/di` uses a conditional import: Android/desktop get the Drift repository; web gets the existing `PrefsConversationStore` (or an in-memory store for session-only launches). `useNewStorage` is forced `false` on web. This keeps `flutter build web` green without shipping a second storage implementation.

## 6. AI core

### 6.1 Domain types

```dart
class AiMessage {
  final AiRole role;                 // system | user | assistant
  final List<AiPart> parts;
}
sealed class AiPart {}
class TextPart extends AiPart { final String text; }
class ImagePart extends AiPart { final Uint8List bytes; final String mime; }

class AiOptions {
  final int? maxTokens;              // null = provider default
  final double? temperature;
  final double? topP;
  final int? seed;
  final List<String>? stop;
}

class AiRequest {
  final String modelId;
  final List<AiMessage> messages;
  final AiOptions options;
  final bool stream;
}

sealed class AiEvent {}
class AiDelta extends AiEvent { final String content; final String reasoning; }
class AiUsage extends AiEvent { final int? prompt; final int? completion; }
class AiFinished extends AiEvent { final String? finishReason; final bool truncated; }
class AiNotice extends AiEvent { final AiNoticeKind kind; final String detail; }
class AiFailure extends AiEvent { final AiError error; }

enum AiErrorKind {
  notConfigured, network, timeout, unauthorized, rateLimited,
  outOfCredits, invalidRequest, contextLength, contentFilter,
  server, canceled, unknown,
}
```

`AiService` exposes `listModels()` and `Stream<AiEvent> stream(AiRequest)`. `complete()` becomes a convenience wrapper over `stream()` and is kept for tests.

### 6.2 Transport

- `RiverClient` owns one `http.Client`; sets `HttpClient.connectionTimeout` when the underlying client is an `IOClient`.
- Request timeout: `AppSettings.requestTimeout` (default 300 s; `0` disables it; otherwise range 30–1800 s). It applies to connect + headers. A stream has a per-event idle timeout of the same value and **no total deadline**; the Stop control is the user's escape hatch.
- Response caps: 8 MB / 4 M chars (both configurable, 1–32 MB and 256 K–16 M chars). Exceeding either emits `AiFailure(server)` with a "response too large" detail.
- Headers: `Authorization: Bearer`, `Content-Type: application/json`, `Accept: text/event-stream`, `User-Agent: ChatterBox/<version>`.
- Request body: `model`, `messages`, `stream`, optional `max_tokens`, `temperature`, `top_p`, `seed`, `stop`, `stream_options: {include_usage: true}`. Image parts become `{"type":"image_url","image_url":{"url":"data:<mime>;base64,..."}}`.
- Redirects: only same-origin redirects are followed; a cross-origin redirect is refused so the key is never sent to another host. (The current client leaves the default 5-hop behaviour in place; this rewrite makes it explicit.)

### 6.3 Retry policy

`RetryPolicy` (settings-backed):

| Setting | Default | Range |
|---|---|---|
| `retryAttempts` | 3 | 0–5 |
| `retryBaseDelay` | 1 s | 200 ms–10 s |
| `retryMaxDelay` | 30 s | 1–120 s |

- Retry on: network errors, timeouts, 408, 425, 429, 500, 502, 503, 504.
- Do not retry: 400, 401, 402, 403, 404, 422, other 4xx.
- Honor `Retry-After` (seconds or HTTP-date), capped at `retryMaxDelay`. With no header, exponential backoff `base * 2^attempt` plus ±20% jitter.
- Each retry emits `AiNotice(retrying, attempt)` so the UI can show "إعادة المحاولة 2/3" without a modal.
- Cancellation aborts the current attempt and any pending delay; no further retries.
- Retries only apply before the first byte of a streamed answer. Once deltas have been emitted, a failure preserves the partial text and does not silently restart (which would duplicate content).

### 6.4 SSE decoder

- Accepts `data:` payloads split across multiple lines, ignores `:` comments, `event:`, `id:` and `retry:` fields.
- Emits `AiDelta` for `choices[0].delta.content` and `.reasoning_content`.
- Emits `AiUsage` when `usage` is present (including the final usage frame with `stream_options.include_usage`).
- `finish_reason`:
  - `stop` → normal finish.
  - `length` → `AiNotice(length)` and finish.
  - `content_filter` → `AiNotice(contentFilter)` and finish; the UI labels the bubble as filtered.
  - other/unknown → finish with the raw reason in diagnostics.
- `[DONE]` terminates. A clean socket close without a terminal frame emits `AiFinished(truncated: true)`.
- A malformed JSON frame emits `AiNotice(parseError)` and is counted; it does not drop accumulated text or terminate the stream.
- The decoder never stores unbounded state: the 8 MB / 4 M char caps apply.

### 6.5 Error mapping

| Condition | Kind |
|---|---|
| Missing/invalid key (local) | `notConfigured` / `unauthorized` |
| 401/403 | `unauthorized` |
| 402 | `outOfCredits` |
| 429 | `rateLimited` (+ `retryAfter`) |
| 400/422 with `context_length_exceeded` (or equivalent code) | `contextLength` |
| 400/422 with `content_filter` | `contentFilter` |
| 408 | `timeout` |
| 5xx | `server` |
| Other 4xx | `invalidRequest` |
| Socket/DNS/TLS | `network` |
| User stop | `canceled` |
| Anything else | `unknown` |

`AiError` carries `statusCode`, `providerCode`, `retryAfter`, `requestId` (when present) and a sanitized message (max 500 chars). Error bodies are capped at 8 KB. The UI copy is localized from `kind`, never from the raw provider text.

### 6.6 Context budget

`ContextPolicy`:

- `auto` (default): estimate tokens and keep the newest messages that fit `contextBudgetTokens` (default 100,000, range 4,000–1,000,000).
- `full`: send every message. On a `contextLength` failure, drop the oldest 25% (but keep the newest user turn and system prompt) and retry up to 2 times; emit `AiNotice(contextTrimmed)`.
- `custom`: same as auto with a user-supplied token budget.

Estimator: `ceil(utf16Length / 3.2)` per text part, +4 tokens per message, +1,000 tokens per image, +250 per PDF page description, +`ceil(transcriptChars / 3.2)` for audio. It is deliberately conservative. The estimate is shown in Advanced → Diagnostics after each turn alongside the provider's reported usage.

Trimming always keeps the system prompt and the newest user turn. If a single user turn exceeds the budget, it is sent intact; a `contextLength` failure is surfaced with the estimate and a "reduce context" action. Every trim emits `AiNotice(contextTrimmed, droppedCount)`; the chat UI shows a one-line banner, never a modal.

### 6.7 Model catalog

- Live `GET /models` remains the source of truth.
- Known metadata (display name, reasoning, vision, context window) is merged from a local catalog.
- The catalog is expanded to cover current River models; unknown ids get the raw id, text-only capabilities, and a "capabilities unknown" badge.
- Advanced allows overriding vision/context for a model.
- `effectiveModel` falls back to the default only when the saved id disappears; it never sends a stale id while the list is loading (the current behaviour keeps the stale id; the new client waits for the list or uses the saved id with a warning).

## 7. Input pipeline

### 7.1 Attachment model

```dart
class Attachment {
  final String id;
  final InputKind kind;        // image, pdf, text, audio, video, file
  final String mime;
  final String name;
  final int sizeBytes;
  final String? localPath;     // app-private original
  final Uint8List? bytes;      // small files only
  final String? derivedText;   // OCR / transcript / description
  final int? width, height, durationMs;
  final String sha256;
}
```

`DraftAttachment` is the pre-send form (path/bytes + status). `NormalizedAttachment` is the post-pipeline form (parts + derived text + provenance). Provenance (`native`, `vision-model`, `ocr`, `transcript`, `frames`) is shown as a small chip, so the user can see what was auto-converted.

### 7.2 Routing matrix

| Input | Selected model supports it? | Action |
|---|---|---|
| Image | Vision yes | Resize/EXIF-strip, send as `ImagePart`. |
| Image | Vision no | Try the configured vision fallback model (default: first catalog model with `supportsVision`). Send a bounded prompt: "Extract all text, then describe the image for a text-only model." Use the returned text. |
| Image | No vision model available | On-device Tesseract OCR (`ara` + `eng` traineddata). ML Kit is not used: its Text Recognition v2 supports Latin/CJK/Devanagari but not Arabic. If the image has no text, return a clear "no OCR text and no vision model" error. |
| PDF | — | Extract text with `pdf_text`; normalize Arabic presentation forms (NFKC) and reorder RTL lines. If the text layer is empty/too short, render up to 10 pages at 150 DPI with `pdfx`, then use the image path above. |
| Text/code/CSV/JSON | — | Read as UTF-8 (fallback latin-1), cap 10 MB, include the file name and a language hint. |
| Voice note (recorded in app) | — | `speech_to_text` (ar-EG/en-US, device locale), max 10 min. |
| External audio | — | Remote OpenAI-compatible transcription (`/audio/transcriptions`, configurable base URL/model/key/language), max 25 MB / 30 min. If unconfigured, a clear error. |
| Video | — | Extract 3 frames (10/50/90%, max 1280 px) via `video_thumbnail`; run the image path on each. Extract the audio track via the `AudioExtractorPort` (ffmpeg adapter) and run the external-audio path. If audio extraction is unavailable, send frames + a notice. |
| Unknown binary | — | Try UTF-8 text; if it fails, a clear "unsupported file type" error. |

Automatic means no dialog asking the user to pick a fallback. The pipeline chooses the first available path in the matrix, records the provenance, and sends. If every path fails, the message is not sent and an inline error explains why.

### 7.3 Limits (defaults, all configurable in Advanced)

| Limit | Default | Range / notes |
|---|---|---|
| Attachments per message | 10 | 1–20 |
| Size per attachment | 25 MB | 1–100 MB |
| Total per message | 50 MB | 5–200 MB |
| Text file read | 10 MB | 1–50 MB |
| PDF pages rendered for OCR | 10 | 1–30 |
| Image max dimension | 2048 px | 512–4096 |
| Audio duration | 30 min | 1–120 min |
| Video duration | 10 min | 1–30 min |
| Video frames | 3 | 1–6 |

The user can set "unlimited" for attachments; the pipeline still enforces a hard 200 MB per-message ceiling to avoid OOM and a 1 GB free-disk check before writing.

### 7.4 Security and privacy

- Originals are written to app-private storage and encrypted with the conversation key; temp decrypted files live in the cache dir and are deleted on app pause/exit.
- EXIF (GPS, device) is stripped from images before sending.
- PDFs are never executed; only parsed/rendered.
- OCR and speech recognition may run on-device; the Advanced screen states which path is on-device vs remote.
- Remote transcription uses the configured endpoint and key; it is never sent to River unless the user points it there.
- Attachment names and derived text are encrypted at rest like messages.

### 7.5 UI

- Composer gets an attach button (bottom sheet: gallery, camera, file, voice). Existing send/stop controls stay.
- Draft attachments render as chips with thumbnail/type icon, name, size, status (`normalizing`, `ready`, `failed`), remove.
- While normalizing, Send is disabled with a compact progress row; the user can cancel.
- The sent message bubble shows a thumbnail strip and an expandable "what the model received" section (derived text/provenance).
- Errors are inline in the composer, not a modal question. A failed normalization can be retried or removed.
- The empty state and all existing l10n keys remain; new keys are added to both ARB files.

## 8. Settings

`AppSettings` is a typed immutable model stored in the Drift `settings` table as one row per setting key (`key`, JSON-encoded `value`). Secure values (API key, transcription key) stay in `flutter_secure_storage`.

| Group | Field | Default | Range |
|---|---|---|---|
| Context | policy | auto | auto/full/custom |
| Context | budgetTokens | 100,000 | 4,000–1,000,000 |
| Context | showTrimNotice | true | bool |
| Generation | maxTokens | 4,096 | 1–131,072 (presets 512…32,768) |
| Generation | temperature | unset | 0–2 |
| Generation | topP | unset | 0–1 |
| Generation | seed | unset | int |
| Generation | stop | empty | up to 4 strings |
| Network | requestTimeoutSeconds | 300 | 0 (no timeout) or 30–1,800 |
| Network | retryAttempts | 3 | 0–5 |
| Network | retryBaseDelayMs | 1,000 | 200–10,000 |
| Network | retryMaxDelayMs | 30,000 | 1,000–120,000 |
| Input | maxAttachments | 10 | 1–20 |
| Input | maxAttachmentMb | 25 | 1–100 |
| Input | maxTotalMb | 50 | 5–200 |
| Input | imageMaxDimension | 2,048 | 512–4,096 |
| Input | ocrMode | auto | auto/vision/on-device |
| Input | visionFallbackModel | auto | model id or auto |
| Input | transcriptionBaseUrl | empty | https URL |
| Input | transcriptionModel | empty | string |
| Input | transcriptionLanguage | auto | string |
| Storage | pageSize | 30 | 10–100 |
| Storage | messagePageSize | 100 | 20–500 |
| Storage | searchScope | last500 | last100/last500/all |

Validation is centralized in `AppSettings.validate()`; invalid stored values fall back per field (never reset the whole settings object). "Reset to defaults" is explicit and confirmed.

Advanced screen sections mirror the table, with a Diagnostics card (last usage, estimate, DB counts, migration state, app version) and a Storage card (backup status, delete backup, clear cache).

## 9. Chat state and use cases

`ChatState` is UI state, so it lives in `features/chat/presentation/providers` (not `domain/`; R3 forbids Riverpod in domain). Domain use cases return plain results. It is new and immutable:

```dart
class ChatState {
  final AsyncValue<ConversationPage> conversations;
  final String? activeId;
  final AsyncValue<MessagePage> messages;
  final StreamingState? streaming;      // buffer + reasoning + model
  final List<DraftAttachment> drafts;
  final NormalizationState? normalizing;
  final ChatNotice? notice;             // trim, retry, filtered, partial
}
```

Use cases (one class per action, injected into the notifier):

- `LoadConversationPage` — first page + next page.
- `OpenConversation` — loads the newest message page, sets active id.
- `LoadEarlierMessages` — walks `beforeSeq`.
- `SendTurn` — normalizes attachments, builds `AiRequest` via `ContextBudget`, streams, persists the assistant message once at terminal, persists partials on error/stop.
- `Regenerate` — replaces the last assistant message.
- `EditLastUserTurn` — truncates after the edited turn, re-sends.
- `DeleteConversation`, `ClearAll`.
- `SearchConversations` — titles first, then message text in an isolate.
- `ExportConversation` — Markdown to clipboard (unchanged).

Streaming rules:
- Deltas update a local buffer and `StreamingState` only; no DB write per delta.
- On `AiFinished`: write one assistant message with text, reasoning, usage, finish reason.
- On `AiFailure` after deltas: write a partial assistant message with `truncated=true` and an `errorCode`; show a retry affordance. On failure before any delta: no message, show the error bubble.
- On user stop: persist the partial with `finishReason=canceled`.
- On `content_filter`: persist the partial, mark the bubble as filtered, show a notice.
- On `contextTrimmed`: set `ChatNotice` for the **next** request and show a one-line banner above the composer; auto-dismiss after send.

Pagination:
- Conversations screen uses a `ScrollController`; when near the end and `hasMore`, load the next 30.
- Opening a conversation loads the newest 100 messages; the list shows a "load earlier" button at the top when more exist.
- Deleting the active conversation selects the next newest; clearing returns to the empty state.

## 10. Rollout phases

Each phase is a separate commit (or a small commit series) and must pass the gates. Flags default off; a phase flips its flag only after parity.

### Phase 0 — Foundation (no user-visible change)
- Add Drift/`build_runner` deps, schema, generated code, test bootstrap (`winsqlite3.dll` on Windows), `CoreFlags`.
- Add characterization tests for the current AI/storage behavior (error mapping, SSE, 40/24k trim, prefs round-trip).
- CI gains a generated-code check.
- Acceptance: analyze 0, all existing tests pass, flags off = identical.

### Phase 1 — AI core
- Implement `AiRequest`/`AiEvent`/`AiError`, `RiverClient`, SSE decoder, retry, context budget, model catalog.
- Wire behind `useNewAiCore`; run parity matrix against the old service for 200/400/401/402/403/404/429/500, malformed SSE, truncated stream, cancel.
- Flip the flag after parity.
- Acceptance: parity matrix green; retry/context/partial tests green; old service untouched.

### Phase 2 — Storage
- Implement Drift DB, repositories, encryption fields, pagination, search, migration.
- Wire behind `useNewStorage`; add a debug-only `verifyStorageParity` flag that reads both stores and compares conversation count, id set, message counts and per-thread hashes on every launch until parity is signed off.
- Flip the flag, run migration on a real device with existing chats, verify every thread opens.
- Acceptance: 100-conversation fixture migrates losslessly; boot does not load all messages; page load < 100 ms for 1,000 conversations; old keys deleted only after verification.

### Phase 3 — Inputs
- Implement `Attachment`, orchestrator, file/text/PDF/image adapters, Tesseract OCR (`ara`+`eng`), vision fallback.
- Then audio (in-app STT, remote transcription) and video (frames + audio).
- Wire behind `useNewInputs`; add composer UI and message attachment strips.
- Acceptance: fixture matrix for each type and each fallback path; no modal questions; failed normalization leaves the message unsent with an inline reason.

### Phase 4 — Settings + state
- Implement `AppSettings`, Advanced screen, new `ChatState`/use cases, pagination UI.
- Wire behind `useAdvancedSettings`; keep the old UI path until the new notifier has parity.
- Acceptance: every limit is editable and persisted; defaults reproduce current behavior except where the new design intentionally raises limits; widget tests for each section.

### Phase 5 — Cleanup
- Delete `prefs_conversation_store.dart`, `memory_conversation_store.dart` (unless kept for tests), `chat_history_window.dart`, `river_ai_service.dart` and the old providers once no flag references them.
- Update `README.md` (limits, storage, inputs, dependencies, test counts), `CONTRIBUTING.md` (generated-code gate), `PRIVACY.md` (remote transcription/vision routing), and the architecture docs.
- Remove the flags.
- Acceptance: boundary test passes; test count >= the phase-4 count; `rg` finds no references to deleted symbols; full gates green.

## 11. Testing

### Unit
- Token estimator and context budget: empty, system-only, one huge turn, 40/24k legacy fixture, auto/full/custom, image/audio overhead.
- Retry policy: 429 with/without `Retry-After`, 500, network, 400 (no retry), cancel during delay.
- Error mapper: 401/402/403/404/408/422/429/500/`context_length_exceeded`/`content_filter`.
- SSE decoder: multi-line data, comments, usage, `[DONE]`, clean close, malformed JSON, truncated stream, content_filter.
- Normalizer: each MIME type, each fallback (vision model, OCR, transcript, frames), missing capability error.
- Encryption: per-field AAD, tamper detection, file round-trip.

### Integration
- Drift in-memory: CRUD, pagination, `seq` monotonicity, cascading delete, search, settings round-trip.
- Migration: legacy plaintext array, v2 envelopes, mixed, corrupt record, interrupted migration, idempotent rerun.
- Attachment store: encrypted file write/read/delete, temp cache cleanup, disk-full guard.

### Widget
- Advanced settings: validation, persistence, reset.
- Composer: attach, normalize, remove, retry, send disabled while normalizing.
- Chat: pagination, trim banner, retry notice, partial answer after error, content_filter label.
- Conversations: load more, search, delete active.

### Performance
- 1,000 conversations / 10,000 messages: boot opens DB < 500 ms; first page < 100 ms; memory < 150 MB (debug device baseline).
- Streaming 100 KB: UI frame budget not exceeded; no per-delta DB writes.
- Migration 1,000 threads < 5 s on a mid-range device.

### Gates
- `dart format --output=none --set-exit-if-changed lib test`
- `flutter analyze --no-pub`
- `flutter test --no-pub`
- `dart run build_runner build --delete-conflicting-outputs` then `git diff --exit-code` (generated code committed)
- `flutter build apk --debug --no-pub`
- Architecture boundary test (R1–R12) with no allow-list.

## 12. Risks and mitigations

| Risk | Mitigation |
|---|---|
| Migration data loss | Transaction batches, per-thread hash verification, encrypted `legacy_backup`, old keys deleted only after success, retry banner. |
| Drift codegen drift | Generated files committed; CI runs build_runner and fails on diff. |
| Provider capabilities unknown | Catalog overrides in Advanced; unknown models default to text-only with a badge; no silent assumptions. |
| External audio/video need a service | `TranscriberPort` with a configurable OpenAI-compatible endpoint; clear inline error when unconfigured; frames-only fallback for video. |
| APK size from Tesseract/ffmpeg | Phase 3 split: images/PDF/text first; audio/video behind a separate flag and a size budget review. Tesseract Arabic accuracy is secondary to the vision model and must be measured on real fixtures. |
| `sqlite3` native lib on test hosts | Test bootstrap uses `winsqlite3.dll` on Windows and `libsqlite3` on CI; document in CONTRIBUTING. |
| Key loss after storage change | The conversation key stays in Keystore and the recovery-code flow is untouched; migration never rotates the key. |
| UI regressions while rewiring | Flags + existing widget/golden tests; default settings reproduce current screens. |
| Scope creep | Phases are independently shippable; no phase starts before the previous gates pass. |

## 13. Acceptance summary

The rewrite is done when, on a real Android device with the owner's existing chats:

1. All legacy conversations open with their messages, titles and timestamps intact.
2. No app-imposed cap blocks a normal personal use case; every remaining cap is editable in Advanced.
3. A transient 429/5xx/timeout retries automatically and a failed stream keeps its partial answer.
4. Images, PDFs, text files, voice notes, external audio and video can be sent; the pipeline auto-converts when the selected model lacks the capability and never asks a fallback question.
5. The UI looks and navigates exactly as before at default settings, in Arabic and English.
6. `dart format`, `flutter analyze`, `flutter test`, build_runner check, debug APK build and the architecture boundary test are all green.

## 14. Dependencies (candidate set)

| Package | Purpose | Phase |
|---|---|---|
| `drift`, `drift_flutter` | SQLite ORM + DB opening | 0 |
| `drift_dev`, `build_runner` | codegen | 0 |
| `uuid`, `crypto`, `mime`, `path`, `path_provider` | ids, hashes, MIME, paths | 2 |
| `image_picker`, `file_picker` | pickers | 3 |
| `pdf_text`, `pdfx` | PDF text + page rendering | 3 |
| `flutter_tesseract_ocr` + `ara`/`eng` traineddata | on-device OCR (Arabic + English) | 3 |
| `speech_to_text` | in-app voice notes | 3 |
| `video_thumbnail` | video frames | 3 |
| ffmpeg adapter (e.g. `ffmpeg_kit_flutter_new`) | video audio extraction | 3, only if license/size review passes; otherwise a small Android platform channel using `MediaExtractor` |

Exact versions are resolved with `flutter pub add` at Phase 0/3; no version is pinned in this document.

## 15. What stays untouched

- `lib/core/data/crypto/conversation_cipher.dart` key lifecycle and recovery-code flow.
- `lib/core/data/keys/**` secure storage.
- `lib/features/notifications/**`.
- `lib/features/recovery/**` and the web encryption gate.
- Theme, tokens, routes, l10n source files (new keys are additive).
- `server/`, `store/`, platform folders, signing config.
- The proxy remains optional; the app still defaults to `https://api.river.ai/v1`.

## 16. Spec self-review

- Placeholders: none.
- Internal consistency: the flags, phases, schema and acceptance criteria agree; Phase 2 starts only after Phase 1 parity; Phase 3 depends on the storage attachments table.
- Scope: one implementation plan can cover Phases 0–2; Phases 3–4 are separate plans because they add dependencies and UI. The rollout section states the split.
- Ambiguity: "unlimited" is defined as the stated hard ceiling (200 MB per message, 200 MB total settings) rather than literally unbounded; external audio/video explicitly require a transcriber or degrade with an inline error.

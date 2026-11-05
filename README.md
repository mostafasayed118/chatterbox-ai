# ChatterBox AI

A Flutter AI chat client wired to **River AI** (`https://api.river.ai/v1`, OpenAI-compatible) — with an AI layer, a live model picker and a Settings screen for the API key.

**Status:** working client against the River AI OpenAI-compatible endpoint. The provider layer, the model picker and the Settings screen (API key / base URL / selected model) are implemented; the app talks to the provider **directly**, which is fine for local development and for a personal build, but a store release must go through a backend proxy — see [Security](#security).

**Core rewrite status (2026-11-04):** Phases 0–4 landed on `rewrite/core`. Android now stores history in Drift/SQLite with per-field AES-256-GCM, migrates the legacy SharedPreferences history once, and the chat sends every turn through the new `AiGateway` with a configurable context budget, retry policy, timeout and sampling. An **Advanced settings** screen exposes those controls plus the input caps. The composer accepts documents and images through a normalization pipeline (Plan 3A); voice, external audio, video and OCR remain Plan 3B. The pre-rewrite `AiService` path stays available for rollback with `--dart-define=USE_NEW_AI_CORE=false`.

## Features

- **Onboarding flow** — shown once: a consent gate, then an optional API-key step that checks the `rv_` prefix and confirms the write (on the web the key is kept for the session only, and the step says so), then the app opens straight into the chat.
- **Streaming replies** — the answer grows token-by-token over server-sent events in a single bubble. Live partial text is held in `streamingAnswerProvider` and the final assistant message is committed once at the terminal event, so each answer costs exactly one persistence write. A **Stop** control cancels the request mid-answer.
- **Markdown replies** — assistant messages render through `flutter_markdown_plus`: headings, lists, links, inline code and fenced code blocks (forced LTR so they stay readable in Arabic). A truncated answer is labelled. The copy button is rendered only for a non-empty `Message.text`; app-generated failures render localized text from an error code and may have an empty `text`, so not every error bubble is copyable (user messages stay plain text).
- **Chat UI** — message bubbles that mirror under RTL, an empty state with example prompts, a retryable error bubble, a reasoning block for chain-of-thought, and accessible labels. The newest answer can be regenerated, and the last user turn can be edited and re-sent.
- **River AI provider** — model listing, streaming and non-streaming completions against an OpenAI-compatible API, with a typed error taxonomy (auth / rate limit / network / invalid request / server).
- **Model picker** — the model list is fetched live from the provider; the selection is persisted.
- **Conversation history** — on Android each thread is stored in Drift/SQLite (`chatterbox.sqlite`) with per-field AES-256-GCM envelopes, a message table and a summary table; the legacy `chat.conversation.<id>` SharedPreferences records are migrated once and deleted only after verification. Web and flag-off builds keep the prefs store. Threads are listed newest-first with a derived title and a locale-aware timestamp; search across titles and message text (200 ms debounce), open, create, and delete. On the web the key is unlocked from a passphrase at launch and kept only in memory. Creating a thread is never blocked by the size of the saved history, and no existing thread is ever deleted to make room. Threads can be renamed, and exported as a Markdown transcript copied to the clipboard.
- **Attachments (Plan 3A + voice notes)** — the composer accepts text/code/CSV/JSON, PDFs and images. Text is read and language-tagged; a PDF uses its text layer, or renders up to the configured page count and describes each page when it is a scan; an image is EXIF-stripped, resized and sent natively to a vision model, or described by the first vision-capable catalog model for a text-only one. A microphone button turns on-device dictation into the composer (Android/iOS). External audio files are transcribed through the configured OpenAI-compatible `/audio/transcriptions` endpoint (model and language live in Advanced settings; the chat base URL/key are reused). Videos are sampled into the configured number of frames (default 3, at 10/50/90% of the duration) and described for the model. Drafts show a status chip and block Send until ready; a failed conversion is removable and never silently dropped. Attachment limits live in Advanced settings.
- **Settings** — API key (platform secure storage; memory-only on web), base URL, selected model, a persisted system prompt (200,000 characters by default), theme, language and clear-all. On the gateway path an **Advanced settings** screen owns the context policy/budget, output tokens (1–131,072), temperature, top-p, seed, stop sequences, request timeout, retries, message/system-prompt caps, attachment limits and the trim notice. The legacy 512 / 1024 / 2048 / 4096 dropdown remains only for the flag-off path.
- **English + Arabic, with RTL** — all copy rendered through the widget tree comes from `gen_l10n`; the language switcher persists, unsupported locales fall back to English, and `intl` formats dates per locale. The notification scheduler's no-`BuildContext` fallbacks stay English and are not rendered by the current UI.
- **Opt-in daily reminder** — local notification on Android, iOS and macOS; permission requested only when you enable it; inexact scheduling; reconciled with the OS at launch and on resume.
- **Light & dark themes** — brand blue (`#3369FF`) palette with a readable composer in both themes.

## Security

**The API key is not compiled into the app.** It is resolved at runtime, in this order:

1. the key the user saved in **Settings**, stored in **platform secure storage** (Android Keystore–backed encryption via `flutter_secure_storage`, iOS Keychain); or
2. `String.fromEnvironment('RIVER_API_KEY')`, i.e. injected at build time for local development runs:
   `flutter run --dart-define=RIVER_API_KEY=<your-key>`

> **Secure storage protects the key at rest, not from the device owner.** It is not readable from a filesystem dump of an unrooted device, but on a rooted or jailbroken device with the app unlocked it can still be extracted. Treat a Settings-entered key as a **personal / development** key, not as a secret you can safely ship to strangers.

That is the *only* honest way to run a key client-side, and it still has a hard limit:

> **A key baked into a Flutter binary is extractable from the shipped app.** `String.fromEnvironment` values are compiled into the Dart snapshot, and the snapshot ships inside the app bundle. Anyone with the APK/AAB (or the app on a rooted device) can recover the key.

> **Never pass a real `RIVER_API_KEY` to a build you distribute.** Debug builds
> embed every `--dart-define` value in the kernel snapshot written under
> `build/`, so a key used for a local debug run is recoverable from the build
> output. Keep local build artifacts private and delete them when done.

Therefore:

- **Local dev / personal use** — a key typed into Settings, or a `--dart-define` key on a build you never distribute, is acceptable.
- **A store release must terminate at a backend proxy** that holds the key server-side. The app then talks to *your* endpoint, and the endpoint talks to River AI. The key never leaves the server.

The proxy should implement:

- **Authentication** — identify the caller before spending the key.
- **Per-user quota** — a spend cap, not just a burst cap.
- **Rate limiting** — e.g. 30 requests/minute/user.
- **Input length limits** — reject oversized prompts and histories before they reach the provider.
- **Safe error logging** — log provider failures server-side; never echo the key, and never leak raw provider payloads to the client.

### Client-side protections

These reduce accidental exposure and abuse; they do not replace the proxy.

- **Base-URL validation** — the base URL must be `https://` with a non-empty host and no userinfo, query or fragment. The validator accepts plain `http://` only for the loopback hosts `localhost` / `127.0.0.1`, but Android and iOS builds do not allow cleartext: the Android network-security config blocks it app-wide in every build type (no debug override or trust anchor is checked in) and iOS has no ATS exception, so a plain `http://localhost` proxy fails there today — use HTTPS. The web build permits loopback HTTP because `web/index.html`'s CSP allows `http://localhost:*` and `http://127.0.0.1:*`. Stored, legacy and build-time values are re-validated when read and again at the service boundary, so a tampered preference cannot redirect the key. Changing the host requires an explicit confirmation before the saved key is sent to it.
- **Sanitized provider errors** — error text from the provider is read from at most 8 KiB of the error body, stripped of control characters, whitespace-collapsed and capped at 500 characters before it reaches the UI, and it is mapped to the typed error taxonomy.
- **Model-list dedupe** — duplicate ids returned by the provider are dropped (first occurrence wins), so the picker never shows the same model twice.
- **Keychain-failure signal** — if secure storage cannot confirm a write, the key is kept in private preferences for that build/session and the app reports that it could not persist the key instead of silently losing it.
- **Key removal is durable** — Remove key deletes the secure value, removes the legacy plaintext copy and writes a removal tombstone, so a later launch cannot re-import an old key. If the secure delete cannot be confirmed, the app records the failure instead of claiming a clean wipe.
- **Web API key is memory-only** — on the web the API key lives in the page's memory for the current session only; it is never written to `localStorage` or another persistent store. (The conversation key is separate; see the web conversation encryption bullet below.)
- **Conversation encryption at rest (native)** — Android stores titles, message text, reasoning and error text as AES-256-GCM fields with a per-row AAD (`chatterbox.title.v1:<id>`, `chatterbox.message.text.v1:<messageId>`, …) inside Drift/SQLite. The 32-byte key is generated once and stored in platform secure storage under `chat.encryption_key`; it is never written to preferences or logs. A cross-process lock around first-launch key resolution prevents two launches from creating different keys. The legacy per-thread SharedPreferences envelopes are imported once into `chatterbox.sqlite`, verified by a per-thread SHA-256, backed up in an encrypted `legacy_backup` table, and only then deleted. If the key is wrong or lost, the retryable startup error screen offers a confirmed destructive clear-all reset. Web and flag-off builds keep the original prefs envelope format.
- **Attachment encryption at rest (native)** — image originals are sealed with the same conversation key under `chatterbox.attachment.bytes.v1:<id>` and written to `attachments/<id>.bin` in app-private support storage; derived OCR/description text is sealed as a database column. EXIF/GPS is stripped by the image re-encode before the blob is written. Web has no file store and keeps the original only for the request that carries it.
- **Corrupt or undecryptable envelopes are preserved** — they are skipped when loading, never replaced with plaintext and never deleted automatically, so a temporarily unavailable key or a restored keychain does not destroy history. Envelope-like records with a damaged header or a future version are preserved too, including by the explicit clear action, which reports the incomplete wipe instead of deleting data it cannot prove disposable.
- **Web conversation encryption at rest** — web builds encrypt every thread with the same AES-256-GCM envelope format. On first launch a full-screen gate asks for a passphrase (at least 8 characters); only a PBKDF2-HMAC-SHA256 (210,000 iterations) + AES-256-GCM envelope of the 32-byte data key is written to `chat.web_encryption_wrapped`. The passphrase and the data key are never stored, and the key is held in memory only for that visit. Later launches ask for the passphrase before boot; a passphrase whose key opens no saved envelope is rejected without touching data. The gate can instead start a session-only launch (no conversation data is written; unrelated settings such as theme and language may still be stored), restore the key from a configured recovery code and set a new passphrase, or run the confirmed destructive reset (conversation records, index, tombstones, recovery envelope and the wrapped web key).
- **Web limitation: XSS while unlocked** — browser `localStorage` holds ciphertext at rest, but while the app is unlocked the decrypted history and key are in page memory; injected script (XSS) can read them. A passphrase protects data at rest, not a compromised page.
- **One-time recovery code** — after the native key is available and the history is decrypted at startup, but before the chat UI, a full-screen gate asks the user to save a 256-bit recovery code. The code is generated once per setup, shown exactly once (copyable) and is **never stored**: only a PBKDF2-HMAC-SHA256 (210,000 iterations) + AES-256-GCM envelope of the existing 32-byte key is written to `chat.encryption_recovery`. If the device key is lost, the startup error screen accepts the code, restores the key and retries boot; on the web, the passphrase gate accepts the same code, restores the key and requires a new passphrase. A wrong code leaves all data untouched. Replacing the code from Settings wraps the same live key under a fresh code and immediately invalidates the previous one. Losing both the key and the code still leaves the confirmed destructive clear-all as the only recovery.
- **Wrong or lost key is detected at startup** — boot validates the key against at least one exact v2 envelope when encrypted history exists, and refuses to show a silent empty history or generate a replacement key while ciphertext exists. On the web, the unlock gate runs the same check before boot and treats a key that opens no saved envelope as a wrong passphrase without deleting data. The retryable startup error screen offers the recovery-code path when an envelope exists, plus a destructive, confirmed "clear all chats" recovery that deletes every conversation record and the conversation key, then retries boot.
- **Android backup exclusion** — besides `android:allowBackup="false"`, `dataExtractionRules` excludes `sharedpref`, `database` and `file` from cloud backup and device-to-device transfer.
- **Client-side bounds** — every app-imposed bound is configurable in Advanced settings: the composer accepts the configured maximum message size (default 1,000,000 characters), the context sent with a turn follows the configured policy and budget (default 100,000 tokens, auto trim), the request timeout/retry count come from the same screen (default 300 s, 3 attempts; `0` disables the timeout), and attachments are bounded per message and in total (default 10 files, 25 MB each, 50 MB total, 10 MB text, 10 rendered PDF pages, 2048 px images). A provider response is capped at 4M characters when streaming and 8 MiB when non-streaming; the error body is inspected up to 8 KiB. The flag-off path keeps the old 8,000-char / 40-turn / 24,000-char / 60 s bounds.
- **R8 is still disabled** — enabling shrinking/obfuscation crashed the Pigeon-generated plugin code, so release builds are not obfuscated.

These are client-side guards only. The proxy must still enforce authentication, per-user quota, rate limits and input limits.

The app also exposes a **base URL** setting (and a `RIVER_BASE_URL` build-time override), so pointing it at a local proxy instead of River AI is a one-field change.

## Backend proxy contract

The contract this app's `AiService` seam implies — one turn, one string in, one string out — is insufficient for a chat app. It has no conversation identity, no role history, no model selection and no usage accounting.

**A pass-through proxy ships in [`server/`](server/README.md).** It is a Cloudflare Worker that holds the provider key server-side, allows only the two calls the app makes, enforces a per-IP rate limit and streams the provider's OpenAI-compatible response back unchanged. The app needs no code change: point `RIVER_BASE_URL` at the Worker. It is deployed at `https://chatterbox-proxy.al3tar66.workers.dev`, but **no build points at it yet**.

**Legacy (insufficient) contract — documented for reference only; the pass-through in `server/` does not implement it:**

```
POST /api/chat
Content-Type: application/json

Request:  { "message": "user's chat message" }
Response: { "response": "AI model's response text" }
Error:    { "error": "human-readable error message" }
```

**Recommended multi-turn contract:**

```
POST /api/chat
Content-Type: application/json
Authorization: <session token issued by your backend>

Request:
{
  "conversationId": "c_8f21",
  "messages": [
    { "role": "user", "content": "..." }
  ],
  "model": "deepseek-ai/DeepSeek-V4.1-Flash"
}

Response (success):
{
  "reply": "...",
  "conversationId": "c_8f21",
  "usage": { " ... " }
}

Response (error):
{
  "error": { "code": "rate_limit", "message": "..." }
}
```

Notes:

- `conversationId` is issued by the server on the first turn and echoed back afterwards, so the server can own the history, the per-user quota and the moderation state.
- `messages` carries the whole exchange with `role` values (`system` / `user` / `assistant`); the client sends what it has, the server decides what to keep.
- `model` is the provider model id chosen in the app.
- `usage` reports token counts so the backend can bill and quota per user.
- `error.code` is a stable machine-readable slug (`rate_limit`, `unauthorized`, `invalid_request`, `upstream_error`, …); `error.message` is for humans.

Suitable platforms: Firebase Cloud Functions, Cloud Run, Supabase Edge Functions, or a small NestJS service.

## Models

The model list is **fetched live** from the provider (`GET /v1/models`) — the user picks one at runtime, and a newly published model shows up in the picker without a code change. The ids River currently returns:

| Model id | Notes |
|---|---|
| `deepseek-ai/DeepSeek-V4.1-Flash` | default selection |
| `deepseek-ai/DeepSeek-V4.1-Flash-1017` | later snapshot of the same model |
| `zai-org/GLM-5.3-Flash` | emits `reasoning_content` separately |
| `nvidia/NVIDIA-Nemotron-3.5-Super-VL-120B-A12B-NVFP4` | vision-capable |

**Reasoning models and `max_tokens`:** GLM-5.3-Flash returns its chain of thought as a separate `reasoning_content` field and consumes reasoning tokens against the same budget. With a low `max_tokens` the model can spend the whole budget on reasoning and leave `content` **empty**; the app detects that case and shows a localized "reasoning budget" error instead of an empty bubble. Give reasoning models a larger `max_tokens` — Advanced settings offers 1–131,072 output tokens with 4,096 as the default (the flag-off path keeps the 512 / 1024 / 2048 / 4096 dropdown).

## Getting started

```bash
flutter pub get
flutter run
```

With a key (local development):

```bash
flutter run --dart-define=RIVER_API_KEY=<your-key>
```

Pointing at a local proxy instead of River AI:

```bash
flutter run --dart-define=RIVER_API_KEY=<your-key> --dart-define=RIVER_BASE_URL=https://localhost:8787/v1
```

> **It must be `https://` on Android and iOS.** Those builds ship `android:usesCleartextTraffic="false"` and a network-security config that blocks cleartext app-wide, and iOS has no ATS exception; a plain `http://localhost` proxy is rejected there, and the repo does not ship a debug-only `network_security_config.xml` trust anchor. Either terminate TLS on the proxy (adding a debug-only trust anchor for a self-signed cert is a change you would have to make yourself) or expose it through an HTTPS tunnel. Web builds may use a loopback `http://` proxy because `web/index.html`'s CSP allows `http://localhost:*` and `http://127.0.0.1:*`. Do not relax the release config to work around this.

Or skip both: open **Settings** in the app and paste the key there.

## Gates

```bash
flutter analyze --no-pub
flutter test --no-pub
flutter test test/architecture/layer_boundaries_test.dart
flutter test test/ui/scale_overflow_test.dart
dart format --output=none --set-exit-if-changed lib test
```

Measured at the ui/ux close-out (2026-10-29): **0 analyzer issues**, **1020/1020 tests passing**, and the format check covers **206 files with 0 changed**.

Every layout must survive **320dp** wide at **`textScaler` 2.0** in English and Arabic. `test/ui/scale_overflow_test.dart` is the net: it renders the nine probed surfaces at 320×640, 360×640 and 360×780 in both locales at scale 1.0 and 2.0, and fails on any thrown exception, a `RenderFlex` overflow in particular; primary-action visibility is pinned by the per-surface tests (`home_screen_flow_test.dart`, `onboarding_screen_test.dart`, `recovery_code_gate_test.dart`). An overflow there is a bug, not a rough edge.

## Project structure

Features are vertical slices; those that own state or adapters use the same three
layers — `domain/` (pure entities, ports and services), `data/` (adapters) and
`presentation/` (Riverpod state and widgets) — while `auth/` and `settings/` are
presentation-only. `core/` is the shared kernel with the same layers plus the
shared `ai/` module, and `app/` is the composition root — the only code allowed
to construct adapters.

```
lib/
├── main.dart
├── app/                          # composition root: may import every layer
│   ├── app.dart                  # MaterialApp + theme wiring
│   ├── bootstrap/                # bootstrapApp, the web bootstrap, BootstrapResult
│   ├── di/                       # app_overrides (ports -> adapters), app_providers
│   ├── listeners/                # persistence_failure_listener, reminder_reconciler
│   └── shell/                    # boot_loader, web_encryption_gate
├── core/
│   ├── ai/
│   │   ├── domain/               # ai_model, ai_gateway, ai_types, ai_error, context_budget, api_config
│   │   ├── data/river/           # legacy service + river_engine, sse_parser, retry_policy, error mapper
│   │   └── presentation/providers/  # ai_providers, ai_gateway, effective_model, max_tokens, system_prompt
│   ├── storage/
│   │   ├── domain/               # field_cipher, settings_repository
│   │   └── data/                 # drift database (tables + generated schema), field cipher, settings repo
│   ├── data/
│   │   ├── crypto/               # conversation_cipher, secret_wrap, conversation_key_lock
│   │   └── keys/                 # secure/memory/web key stores, key_preferences, legacy_key_migration
│   ├── domain/ports/             # key_store, api_key_preferences, conversation_key_verifier
│   ├── presentation/
│   │   ├── clipboard/            # clipboard_service (clipboard writes behind a test seam)
│   │   ├── providers/            # key store, storage
│   │   └── theme/                # app_theme, app_colors, theme_notifier
│   ├── routing/                  # routes (route constants), links (privacy URL)
│   └── utils/                    # app_assets, debug_log
├── features/
│   ├── auth/                     # presentation-only: onboarding provider + screen
│   ├── chat/
│   │   ├── data/                 # prefs/memory stores, drift repository, migration, envelope reader
│   │   ├── domain/               # entities (message, conversation, chat_state), ports, services
│   │   └── presentation/         # providers, screens (home, conversations), widgets
│   ├── notifications/            # domain (ports, reminder settings, service), data, presentation
│   ├── recovery/                 # domain/ports, data (recovery code service), presentation (gate, tile, dialog)
│   └── settings/                 # presentation-only: locale + AI settings screen and widgets
└── l10n/                         # app_en.arb + app_ar.arb and the generated localizations
```

State management: **Riverpod** (`ProviderScope` + `Notifier`/`FutureProvider`). Navigation: imperative `Navigator` with route constants in `lib/core/routing/routes.dart`.

### Design tokens

The theme lives in `lib/core/presentation/theme/`: `app_theme.dart` builds one `ThemeData` per brightness from a single `ColorScheme` — every component theme is derived from that scheme, so a role cannot drift — and registers a `ChatPalette` extension for the chat-specific surfaces (bubbles, composer, reasoning block, status dots). `app_colors.dart` holds the raw palette and the `AppRadius` scale; `theme_notifier.dart` persists the `ThemeMode` — light, dark or system.

- **Radii** — `AppRadius` is the corner scale: `sm` 12, `md` 14, `card` 16, `bubble` 20, `pill` 30. The component themes consume it: text fields take `md`, cards and dialogs `card`, the primary (elevated) buttons the `pill`, so the scale is theme-owned. A few widgets still carry matching literals of their own instead of reading the token (`chat_migration_tile.dart`, `conversation_parts.dart`, the composer's pill at 30), `FilledButton` and `OutlinedButton` are unthemed and keep their M3 defaults, and the 8dp radius on fenced code blocks (`code_block.dart`) is markdown chrome, not part of the scale — all known debt.
- **Type** — eight roles: `headlineSmall`, `titleLarge`, `titleMedium`, `bodyLarge`, `bodyMedium`, `bodySmall`, `labelLarge`, `labelMedium`. `bodySmall` and `labelMedium` carry the muted `onSurfaceVariant` ink, the rest read `onSurface`. Text that sits outside the roles (markdown prose and code, chat bubble text, the streaming answer, the composer input, the reasoning labels) takes its size from `FontSize`.
- **Colour** — widgets read `Theme.of(context).textTheme`, `Theme.of(context).colorScheme` and `Theme.of(context).extension<ChatPalette>()`; literal sizes and colours belong in the theme. `AppColors` is the raw palette that feeds it, not a widget-facing API, because a widget that hard-codes a `Color` cannot follow the brightness switch or the contrast check.
- **`primaryText`** — brand ink is split by brightness. Dark uses `colorScheme.primary` (`#8FA9FF`); light uses `AppColors.primaryTextLight` (`#2A57D8`), because `primary` (`#3369FF`) is only 4.15:1 on the muted light surface and fails AA for text, while `primaryTextLight` clears 4.5:1. `primary` fills; `primaryTextLight` is never a fill.

## Web hosting

The web build is a static SPA. Two hosting shapes work, and only these two are supported — no hosting config is checked in, so pick one and add it to your deploy:

1. **`404.html` rewrite** — copy `build/web/index.html` to `build/web/404.html` at build time, and point the host's 404 handler at `404.html`. The Flutter bootstrap then serves the app for any deep path. Suitable for: Cloudflare Pages, Netlify, GitHub Pages.
2. **`firebase.json` single-page rewrite** —

   ```json
   { "hosting": { "public": "build/web", "rewrites": [ { "source": "**", "destination": "/index.html" } ] } }
   ```

   Suitable for: Firebase Hosting.

Both need the same build output; only the "unknown path → app shell" behaviour differs.

**Security headers:** `web/index.html` ships a `<meta http-equiv="Content-Security-Policy">` tag, and the splash script is the external `web/splash.js` (no inline script is required). The policy allows `https://www.gstatic.com/flutter-canvaskit/` because a plain `flutter build web --release` loads the CanvasKit engine from Flutter's CDN at runtime; building with `--no-web-resources-cdn` lets you drop that origin. Two protections are header-only and must be set by the host as HTTP response headers: `Content-Security-Policy: frame-ancestors 'none'` (a meta CSP ignores `frame-ancestors`) and `X-Content-Type-Options: nosniff`. Set both on every route that serves the app shell.

**Windows icon is stock:** the Android, iOS, web (PWA + favicon) and macOS icons are all generated from the branded 1024 px source by `dart run flutter_launcher_icons`. The Windows `.ico` still carries the scaffold mark because `flutter_launcher_icons` does not list `windows: true`.

## Known limitations / not yet implemented

- **Export is clipboard-only** — a saved conversation exports as a Markdown transcript copied to the clipboard; there is no file or share-sheet export (for example PDF).
- **Backend proxy** — deployed at `https://chatterbox-proxy.al3tar66.workers.dev` (`server/`): auth, route allow-list, per-IP limit and SSE pass-through are implemented and the unauthenticated surface is verified live. **No build points at it yet**, so the app still calls the provider directly; a store build sets `RIVER_BASE_URL` to the Worker and `RIVER_API_KEY` to the proxy token.
- **Analytics / crash reporting** — none. This is deliberate; see `PRIVACY.md`.
- **Splash screen** — the `flutter_native_splash` assets are generated and wired into Android/iOS/web, but the app does not navigate through a Dart splash route: the first route is `/onboarding`, or `/chat` when onboarding was already completed.
- **Apple team** — `DEVELOPMENT_TEAM` in `ios/Runner.xcodeproj/project.pbxproj` is the literal placeholder `REPLACE_WITH_YOUR_APPLE_TEAM_ID`; replace it before any device build or archive. If you have no Apple Developer account, iOS is simply not shippable yet — Android is unaffected.
- **App id** — `com.chatterboxai.app` is a placeholder. You do **not** need to own the domain: neither store verifies domain ownership, they only require a unique, non-`com.example` id. It is still a one-time decision — if someone else registers that id first you cannot use it — so prefer a reverse-DNS id tied to an identity you control (see the note in the repository history). Changing it touches the Android `namespace` + `applicationId`, the Kotlin package directory, and the iOS/macOS/Linux bundle ids.
- **Toolchain warnings** — Flutter 3.47.5 warns that Gradle 8.14, AGP 8.11.1 and Kotlin 2.2.20 are below its *warn* floors. They are on the *error* floors, so the build works; AGP 9 is not usable yet because Flutter's Gradle plugin requires the new DSL.
- **Android/iOS/macOS scheduling precision** — the daily reminder uses `inexactAllowWhileIdle` on Android and repeats at the device's local wall time; `flutter_timezone` resolves the IANA zone into `tz.local` on every init and reschedule, so DST changes keep the chosen wall-clock time. Android, iOS and macOS are supported; the web has no scheduling, the Linux plugin has no scheduling, and Windows needs a major `flutter_local_notifications` upgrade. A device timezone change is picked up by the next schedule, and the app also reconciles the reminder on launch and on resume, repairing the cleanup marker and OS drift without opening Settings.
- **Core rewrite / input pipeline status** — Phases 0–4 plus Plan 3A are on `rewrite/core`: Android storage is Drift/SQLite, the legacy history migrates once, the chat sends through `AiGateway`, Advanced settings exposes every knob, and the composer accepts text, PDF and images with automatic routing. Image originals are written to an app-private AES-256-GCM blob store under the conversation key, so the newest image turns are re-sent from disk after a reload; deleting a conversation (or a transcript save that drops a message) removes its blobs. OCR (Tesseract), voice notes, external audio transcription and video are Plan 3B. The flag-off path still uses the pre-rewrite `AiService` and its 8,000-char turns, 40 turns / 24,000 chars and 60 s timeout; Phase 5 removes it.
- **Conversation storage (Android)** — each thread is stored in `chatterbox.sqlite` with per-field AES-256-GCM title/message/reasoning/error columns and a summary table. The legacy per-thread `chat.conversation.<id>` envelopes (and the older `chat.conversations` array) are migrated once, verified by SHA-256, backed up in `legacy_backup`, and only then deleted. The key lives in platform secure storage (`chat.encryption_key`); losing it makes the saved history unreadable. The one-time recovery code (wrapped key envelope in `chat.encryption_recovery`, code never stored) restores the key without touching data; regenerating it invalidates the old code, and losing both the key and the code leaves the confirmed destructive clear-all as the only option. The Phase-2 bridge still loads every thread into memory at boot for the pre-rewrite chat controller; paginated lazy loading is still pending. Web and flag-off builds keep the old prefs envelope format.
- **R8 shrinking/obfuscation is disabled** — enabling it crashed the Pigeon-generated plugin code, so release builds are not obfuscated and the shipped Dart/Java surface is easier to inspect than a hardened build.
- **Release builds are not run in CI** — signing is fail-closed and the keystore is not in the repo, so CI builds debug artifacts only. `flutter build apk --release` / `appbundle` are local, keystore-holder steps.


## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md) for setup, the gate commands and the code conventions of this repo.

## License

Proprietary — all rights reserved. See [LICENSE](LICENSE).

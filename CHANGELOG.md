# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

Audit-remediation pass over the chat path, plus a documentation truth pass for
the current tree.

### P1 completion wave

- **System insets** — system bars are transparent with theme-aware icon
  brightness, and the conversations list is inset above the Android 16
  navigation bar.
- **Regenerate and edit** — the newest answer can be regenerated (the same path
  as Retry), and the last user turn can be edited and re-sent; editing an
  earlier turn is refused so later answers cannot be orphaned.
- **System prompt** — Settings gains persisted custom instructions (up to 4,000
  characters) sent as the leading `system` turn of every request.
- **Onboarding key setup** — after the consent gate, an optional step checks
  the `rv_` key prefix and confirms the key persisted before onboarding
  completes; consent remains required.
- **Configurable token budget** — Settings offers 512 / 1024 / 2048 / 4096
  output tokens, persisted; an invalid stored value falls back to the 1024
  default.
- **Rename and export** — a saved conversation can be renamed, or exported as a
  Markdown transcript copied to the clipboard; a no-op rename writes nothing.
- **Web CSP** — `web/index.html` ships a `<meta>` Content-Security-Policy and
  the splash script moved to the external `web/splash.js`; no inline script is
  required.
- **KDF off the UI isolate** — PBKDF2 for recovery-code and passphrase wrapping
  runs on a background isolate on native platforms; the web has no isolates and
  keeps the inline path.
- **Model discovery** — the model list starts loading in `initState` instead of
  waiting for the first chat turn.

### Final closure (Wave 7)

- Remove key now removes the legacy plaintext copy and writes a tombstone; a
  removed key cannot be re-imported, and an existing secure key is never
  overwritten by an old plaintext value.
- The 100-chat limit blocks new chats instead of deleting the oldest thread; the
  localized limit message is shown in Chats.
- A partially written conversation index is repaired from the per-thread
  records instead of hiding history.
- One seeded store instance handles hydration and writes, so the first save
  after launch only writes changed records.
- The web viewport allows pinch-zoom again.
- The hydration codec, effective-model provider, search index, turn runner, SSE
  pump and `Message` JSON were split into focused units; River tests are split
  by behavior and typography tokens are used throughout.

### Added

- `streamingAnswerProvider` holds live partial text separately from the
  committed message list.
- `conversation_repository`: per-thread persistence under
  `chat.conversation.<id>`, an id index (`chat.conversation_ids`) and
  `chat.active_conversation_id`, with a one-time migration from the legacy
  `chat.conversations` array and a 100-thread cap.
- Base-URL validation (HTTPS, non-empty host, no userinfo/query/fragment) and an
  explicit host-change confirmation before the saved key is sent to a new host.
- `ChatPalette` theme extension (online/offline/shadow) pinned by contrast
  tests, and route constants in `lib/app/routes.dart`.
- Android `dataExtractionRules` excluding preferences, databases and files from
  cloud backup and device-to-device transfer.
- One shared `FakeAiService` and a `test/helpers/chat_container.dart` builder.
- `ReminderStore`, a reminder settings provider and a settings tile as separate
  layers; settings sections live in `settings_sections.dart`.
- `ClipboardService` behind `clipboardServiceProvider`, so clipboard writes are
  injectable in widget tests.
- Startup hydration decodes saved history off the UI isolate:
  `readHydrationPayload()` passes only strings to
  `compute(decodeHydrationPayload)`, and the result reaches the chat provider
  through `initialChatSnapshotProvider`.
- `.gitattributes` normalizes the working tree to LF, with CRLF for Windows
  scripts and binary treatment for images, fonts and jars.

### Changed

- Renamed the former Gemini-branded chat feature to `chat`; the shared `Message`
  model moved to `lib/core/chat/message.dart`.
- Storage providers now live in `lib/core/storage/storage_providers.dart`.
- The final assistant message is committed once at the terminal event; each
  answer persists with a single coalesced write instead of per-chunk writes.
- Chat search debounces at 200 ms, caches its lowercase projection and the date
  formatter per locale, and message rows reuse their elements through a keyed
  `ListView.builder`.
- Notification service and timezone data initialize lazily, so neither blocks
  `runApp`.
- The copy button is rendered only when a message carries a non-empty
  `Message.text`. App-generated failures render localized text from an error
  code and may have an empty `text`, so not every error bubble is copyable;
  user messages stay plain text.
- Clear-all has dedicated copy and a confirmation step, cancels in-flight
  streams and advances the conversation epoch so a late chunk cannot repopulate
  a cleared thread.
- The picker and the request resolve one effective model (stored selection or
  provider default) instead of two sources of truth.
- The store keeps a storage fingerprint and saves only the active thread.
- The System theme option uses the resolved brightness rather than the raw
  platform value.
- Conversation timestamps follow the platform 12/24-hour setting.
- Settings shows the effective model (stored selection or provider default)
  instead of the stale saved id.
- The settings screen receives its feature tiles from `app.dart`, so the screen
  no longer constructs feature widgets itself.

### Fixed

- SSE events are parsed with typed fields instead of unchecked casts.
- Provider error text is sanitized (control characters stripped, whitespace
  collapsed, 500-character cap) before it reaches the UI.
- Non-ASCII provider error bodies are decoded with malformed input tolerated
  instead of collapsing to an empty message, and non-streaming response bodies
  are read byte-bounded while being accumulated.
- A corrupt conversation id index is recovered by scanning the per-thread keys
  instead of presenting an empty history.
- A reasoning model that returns empty content now surfaces the localized
  "reasoning budget" error instead of an empty bubble, and only when the stop
  reason is `finish_length`.
- Muted chat foreground tokens meet WCAG AA (≥ 4.5:1) on their own surfaces in
  both themes.
- Message rows are keyed by message identity, so duplicate and appended bubbles
  keep their elements and do not shift.
- An empty provider model list renders as offline with a retry instead of an
  empty picker.
- Markdown images render their alt text, or a localized placeholder when the alt
  text is empty.
- Async callbacks check `mounted` before using `context`.

### Security

- Web API key storage is memory-only: the key is never written to `localStorage`.
- Base URL changes require confirmation before the key is sent to a new host;
  the policy lives in `BaseUrlNotifier` and returns a typed `BaseUrlSaveResult`
  (`saved` / `invalid` / `pending`) instead of relying on the screen.
- `keyStoreProvider` fails fast when it is not overridden in `ProviderScope`
  instead of constructing an unusable store.
- Base URLs are re-validated when read (stored, legacy or build-time) and again
  at the service boundary, so a tampered preference cannot redirect the key.
- Client-side bounds: 8,000 composer characters, 40 history turns / 24,000
  characters, 256K characters streaming / 512K bytes non-streaming responses,
  and an 8 KiB error-body inspection cap. Provider model lists are deduped.
  These complement, and do not replace, the backend proxy.
- A failed secure-storage write is surfaced while the key stays in private
  preferences for that build/session, instead of being silently dropped.
- R8 shrinking/obfuscation is disabled to work around a Pigeon crash; release
  builds are therefore not obfuscated.

### Performance

- One persistence write per answer (terminal event only) instead of a write per
  streamed chunk.
- Debounced conversation search and a per-locale date-format cache.
- Lazy notification-channel and timezone-database initialization.
- Saved history is decoded off the UI isolate at startup, so the first chat
  frame does not parse every stored thread.

### Removed

- The former Gemini-branded chat feature folder and its feature-local message
  model.
- `lib/core/utils/app_strings.dart`; user-facing strings come from `gen_l10n`.
- Per-test ad-hoc fakes and `ProviderScope` scaffolding, replaced by the shared
  helpers.
- `KeyStore.isPersistent`, which no caller used.

### Tests

- 907 tests passing at HEAD `bcd6273`; the format gate covers 168 files with 0
  changed; the analyzer reports 0 issues.

## [1.0.0] - 2026-10-21

The scaffold is replaced by a working, branded, bilingual AI chat client.

### Added

- **River AI provider** (`https://api.river.ai/v1`, OpenAI-compatible): model
  listing, streaming and non-streaming completions, with a typed error taxonomy
  (`notConfigured` / `network` / `unauthorized` / `rateLimited` /
  `invalidRequest` / `server` / `unknown`).
- **Streaming replies** over server-sent events. The answer grows in a single
  bubble; per-token persistence is deliberately skipped so a token stream does
  not write to disk a hundred times a second.
- **Markdown replies** (headings, lists, links, inline code, fenced blocks) for
  assistant messages, plus a per-message copy button. User and error messages
  stay plain text. Markdown images render as a text placeholder so third-party
  content can never fetch a URL or read a local file.
- **Model picker**: the list is fetched live from the provider and the choice is
  persisted.
- **Conversation history**: every thread is saved as JSON in local preferences,
  newest-first, with a derived title and a locale-aware timestamp. Open, create,
  delete, delete-all. A corrupt record is dropped instead of losing the history.
- **Settings**: API key, base URL, model, theme, language, privacy policy.
- **Secure key storage** (`flutter_secure_storage`) with a one-way migration
  from the plaintext preferences used by earlier builds.
- **English + Arabic with RTL**: full `gen_l10n` wiring, a persisted language
  switcher, English as the fallback for unsupported locales, and per-locale date
  formatting via `intl`. All copy rendered by the widgets comes from the ARB
  files, including error messages (which are tagged with a code because the chat
  layer has no `BuildContext`); the notification scheduler's no-`BuildContext`
  fallbacks stay English and are not rendered by the current UI.
- **Privacy**: an onboarding consent gate, an in-app policy dialog, and
  `PRIVACY.md`.
- **Opt-in daily reminder** via `flutter_local_notifications`: permission
  requested only when the user enables it, inexact scheduling, and the switch
  refuses to report "on" when nothing was actually scheduled.
- **Branding**: a generated 1024 px icon for Android (incl. adaptive), iOS
  (alpha-free, App Store compliant), web and macOS.
- **CI**: format gate, analyze, test with coverage, debug APK, artifacts;
  Dependabot and a PR template.

### Fixed

- **The chat was unusable**: the message list indexed `messages[index]` under
  `ListView(reverse: true)`, so the newest message rendered off-screen. It now
  indexes `messages[length - 1 - index]`, with a regression test.
- **`flutter build apk` failed outright**: Kotlin 2.1.0 is below Flutter
  3.47.5's floor of 2.2.20.
- **Release signed with the debug key.** Release signing now fails closed until
  `android/key.properties` and a real keystore are supplied.
- **Invisible composer text in dark mode** (`#3E3E3E` on `#3E3E3E`, 1.0:1).
- **Double send** and duplicate billing: the send control is disabled while any
  request is in flight, and the composer is cleared only after the text is
  accepted.
- **Send and clear were one nested button**, so TalkBack announced clear-all as
  "Send message".
- **Scheduled Android reminders could never fire**: the plugin's receivers were
  missing from the manifest.
- **macOS could not reach the network**: the sandbox entitlements were missing
  `com.apple.security.network.client`.
- An in-flight reply could land in the wrong thread, or be truncated, when the
  user switched/cleared conversations. Requests are now routed by conversation
  id and carry a per-thread generation.
- A stalled response body hung the request forever; it now has an idle timeout.
- Ids and ordering were derived from `DateTime.now()`, which is quantised to
  ~15 ms on Windows: threads collided and the list order flaked. Both now use a
  strictly increasing clock plus a process counter.

### Changed

- Bundle id `com.example.*` → `com.chatterboxai.app`; iOS target 12.0 → 15.0;
  macOS 10.14 → 12.0.
- Android manifest hardened: `allowBackup=false`,
  `usesCleartextTraffic=false`, a network-security config, and R8 minification
  (R8 was later disabled — see Unreleased).
- Strict lints (`flutter_lints`, `strict-casts`, `strict-raw-types`,
  `strict-inference`) and a format gate.
- `flutter_launcher_icons` / `flutter_native_splash` moved to
  `dev_dependencies`; the unused `cupertino_icons` dependency removed.
- The `assets` bundle lists individual runtime files, so the 1024 px icon
  masters and the splash logo no longer ship inside the app.

### Known gaps

See the "Known limitations" section of `README.md`. The main remaining gaps: no
analytics/crash reporting (deliberate), no conversation export, and no backend
proxy — a store release must terminate at one.

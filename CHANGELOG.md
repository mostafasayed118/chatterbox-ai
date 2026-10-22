# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

Nothing yet.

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
  formatting via `intl`. Every in-app string comes from the ARB files, including
  error messages (which are tagged with a code because the chat layer has no
  `BuildContext`).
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
  `usesCleartextTraffic=false`, a network-security config, R8 minification.
- Strict lints (`flutter_lints`, `strict-casts`, `strict-raw-types`,
  `strict-inference`) and a format gate.
- `flutter_launcher_icons` / `flutter_native_splash` moved to
  `dev_dependencies`; the unused `cupertino_icons` dependency removed.
- The `assets` bundle lists individual runtime files, so the 1024 px icon
  masters and the splash logo no longer ship inside the app.

### Known gaps

See the "Known limitations" section of `README.md`. The main ones: no
stop-generation, no conversation search/export, `finish_reason: length` is not
surfaced, the notification body is still English, and a fenced code block
inherits RTL direction in Arabic.

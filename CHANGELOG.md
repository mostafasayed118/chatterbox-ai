# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [1.0.0] - 2026-10-21

First release wave: the scaffold is replaced by a working, branded AI chat client.

### Added

- **River AI provider integration** — an OpenAI-compatible client for
  `https://api.river.ai/v1`: model listing (`GET /v1/models`) and chat
  completions, wrapped behind a provider-agnostic `AiService` interface.
- **Live model picker** — the model list is fetched from the provider at runtime
  so newly published models appear without a code change; the selection is
  persisted and the default is `deepseek-ai/DeepSeek-V4.1-Flash`.
- **Settings screen** — API key, base URL and selected model, persisted on the
  device via `SharedPreferences`.
- **Runtime API-key resolution** — the key comes from Settings, or from
  `RIVER_API_KEY` / `RIVER_BASE_URL` build-time defines for local development
  runs. No key is compiled into a distributed build.
- **Typed error taxonomy** — provider failures are mapped onto
  `AiErrorType` (`notConfigured`, `network`, `unauthorized`, `rateLimited`,
  `invalidRequest`, `server`, `unknown`) so the chat screen can react per
  category instead of showing a generic failure.
- **Branding** — web/PWA manifest and index metadata, Windows and Linux window
  titles and resource strings, and a `#3369FF` brand colour across web and
  desktop.
- **Project documentation** — this changelog, a `README.md` that documents the
  real security posture and the recommended backend-proxy contract, a
  `CONTRIBUTING.md` with the conventions of the repo, and a proprietary
  `LICENSE`.

### Changed

- **Chat reliability fixes** — a failed call no longer leaves the input field
  disabled or a half-rendered bubble behind; the error surfaces as a chat-level
  message with the category-specific copy, and the composer is re-enabled.
  Reasoning models that spend their whole `max_tokens` budget on
  `reasoning_content` no longer render as an empty reply.
- **Dark mode** — the real defect was the input field's text contrast
  (1.0:1, unreadable in dark mode), not the AI bubble. The input field was
  corrected; the AI bubble's light-on-dark text measures 9.7:1 and remains a
  visual-glare issue only.
- **Analyzer strictness** — `analysis_options.yaml` now builds on
  `flutter_lints` with `strict-casts`, `strict-raw-types` and
  `strict-inference`, plus the `avoid_print`, `prefer_const_*`,
  `require_trailing_commas`, `use_build_context_synchronously`,
  `unawaited_futures`, `avoid_empty_else`, `cancel_subscriptions`,
  `close_sinks` and `only_throw_errors` rules.

### Security

- Bundle ids moved off the `com.example.*` scaffold to `com.chatterboxai.app`.
- The API key is never compiled into the app; a store release must terminate at
  a backend proxy that holds the key server-side (documented in `README.md`).

### Platform hardening

- Android tooling moved to the built-in Kotlin plugin (Kotlin 2.1.0 → 2.2.20).
- Android/iOS/macOS bundle ids and display names aligned on "ChatterBox AI".

### Known gaps at this release

- No streaming responses — replies arrive complete.
- No conversation persistence or history.
- No i18n and no RTL (Arabic) layout pass.
- No notifications.
- The recommended multi-turn backend proxy is not implemented in this repo.
- Web and macOS icons still carry the stock Flutter mark; the icon generator has
  not been run over the branded asset.

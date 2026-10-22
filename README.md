# ChatterBox AI

A Flutter AI chat client wired to **River AI** (`https://api.river.ai/v1`, OpenAI-compatible) — with an AI layer, a live model picker and a Settings screen for the API key.

**Status:** working client against the River AI OpenAI-compatible endpoint. The provider layer, the model picker and the Settings screen (API key / base URL / selected model) are implemented; the app talks to the provider **directly**, which is fine for local development and for a personal build, but a store release must go through a backend proxy — see [Security](#security).

## Features

- **Onboarding flow** — shown once, then the app opens straight into the chat.
- **Streaming replies** — the answer grows token-by-token over server-sent events, in a single bubble, with per-chunk persistence deliberately skipped so a token stream does not hammer the disk.
- **Markdown replies** — assistant messages render through `flutter_markdown_plus`: headings, lists, links, inline code and fenced code blocks. Each assistant bubble has a copy button.
- **Chat UI** — message bubbles that mirror under RTL, an empty state with example prompts, a retryable error bubble, a reasoning block for chain-of-thought, and accessible labels.
- **River AI provider** — model listing, streaming and non-streaming completions against an OpenAI-compatible API, with a typed error taxonomy (auth / rate limit / network / invalid request / server).
- **Model picker** — the model list is fetched live from the provider; the selection is persisted.
- **Conversation history** — every thread is saved locally, listed newest-first with a derived title and a locale-aware timestamp; open, create, and delete.
- **Settings** — API key (secure storage), base URL, selected model, theme, language, clear-all.
- **English + Arabic, with RTL** — all in-app copy comes from `gen_l10n`; the language switcher persists, unsupported locales fall back to English, and `intl` formats dates per locale. (The local-notification body is still English — see the limitations.)
- **Opt-in daily reminder** — local notification, permission requested only when you enable it, inexact scheduling.
- **Light & dark themes** — brand blue (`#3369FF`) palette with a readable composer in both themes.

## Security

**The API key is not compiled into the app.** It is resolved at runtime, in this order:

1. the key the user saved in **Settings**, stored in **platform secure storage** (Android Keystore–backed encryption via `flutter_secure_storage`, iOS Keychain); or
2. `String.fromEnvironment('RIVER_API_KEY')`, i.e. injected at build time for local development runs:
   `flutter run --dart-define=RIVER_API_KEY=<your-key>`

> **Secure storage protects the key at rest, not from the device owner.** It is not readable from a filesystem dump of an unrooted device, but on a rooted or jailbroken device with the app unlocked it can still be extracted. Treat a Settings-entered key as a **personal / development** key, not as a secret you can safely ship to strangers.

That is the *only* honest way to run a key client-side, and it still has a hard limit:

> **A key baked into a Flutter binary is extractable from the shipped app.** `String.fromEnvironment` values are compiled into the Dart snapshot, and the snapshot ships inside the app bundle. Anyone with the APK/AAB (or the app on a rooted device) can recover the key.

Therefore:

- **Local dev / personal use** — a key typed into Settings, or a `--dart-define` key on a build you never distribute, is acceptable.
- **A store release must terminate at a backend proxy** that holds the key server-side. The app then talks to *your* endpoint, and the endpoint talks to River AI. The key never leaves the server.

The proxy should implement:

- **Authentication** — identify the caller before spending the key.
- **Per-user quota** — a spend cap, not just a burst cap.
- **Rate limiting** — e.g. 30 requests/minute/user.
- **Input length limits** — reject oversized prompts and histories before they reach the provider.
- **Safe error logging** — log provider failures server-side; never echo the key, and never leak raw provider payloads to the client.

The app also exposes a **base URL** setting (and a `RIVER_BASE_URL` build-time override), so pointing it at a local proxy instead of River AI is a one-field change.

## Backend proxy contract

The contract this app's `AiService` seam implies — one turn, one string in, one string out — is insufficient for a chat app. It has no conversation identity, no role history, no model selection and no usage accounting.

**Legacy (insufficient) contract — documented for reference only; no proxy ships with this repo and the app does not call it:**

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

**Reasoning models and `max_tokens`:** GLM-5.3-Flash returns its chain of thought as a separate `reasoning_content` field and consumes reasoning tokens against the same budget. With a low `max_tokens` the model can spend the whole budget on reasoning and leave `content` **empty** — the app then shows an empty bubble. Give reasoning models a larger `max_tokens` (the client default is 1024).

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

> **It must be `https://`.** The release build ships `android:usesCleartextTraffic="false"` and a network-security config that blocks cleartext, and iOS has no ATS exception. A plain `http://localhost` proxy will be rejected. Either terminate TLS on the proxy (a self-signed cert needs a debug-only `network_security_config.xml` trust anchor) or expose it through an HTTPS tunnel. Do not relax the release config to work around this.

Or skip both: open **Settings** in the app and paste the key there.

## Gates

```bash
flutter analyze
flutter test
dart format --output=none --set-exit-if-changed lib test
```

## Project structure

```
lib/
├── app/                  # app.dart — MaterialApp, theme wiring, root navigator
├── core/
│   ├── ai/               # ai_model, ai_providers, ai_service, api_config (+ provider impl)
│   ├── theme/            # theme_notifier (Riverpod), light/dark ThemeData
│   └── utils/            # app_assets, app_colors, app_strings
└── features/
    ├── auth/             # onboarding screen
    ├── chat_gemini/      # chat screen, Message model
    └── settings/         # API key / base URL / model selection
```

State management: **Riverpod** (`ProviderScope` + `Notifier`/`FutureProvider`). Navigation: imperative `Navigator`.

## Web hosting

The web build is a static SPA. Two hosting shapes work, and only these two are supported — no hosting config is checked in, so pick one and add it to your deploy:

1. **`404.html` rewrite** — copy `build/web/index.html` to `build/web/404.html` at build time, and point the host's 404 handler at `404.html`. The Flutter bootstrap then serves the app for any deep path. Suitable for: Cloudflare Pages, Netlify, GitHub Pages.
2. **`firebase.json` single-page rewrite** —

   ```json
   { "hosting": { "public": "build/web", "rewrites": [ { "source": "**", "destination": "/index.html" } ] } }
   ```

   Suitable for: Firebase Hosting.

Both need the same build output; only the "unknown path → app shell" behaviour differs.

**Windows icon is stock:** the Android, iOS, web (PWA + favicon) and macOS icons are all generated from the branded 1024 px source by `dart run flutter_launcher_icons`. The Windows `.ico` still carries the scaffold mark because `flutter_launcher_icons` does not list `windows: true`.

## Known limitations / not yet implemented

- **Stop generation** — a streaming reply cannot be cancelled from the UI yet. Cancelling the subscription is deferred by the HTTP layer (Dart's Stream cancellation only settles on the next event), so the request finishes in the background; its output is discarded, but the tokens are still billed.
- **Conversation search / export** — the list supports open and delete, not search, rename or export.
- **Truncated answers are not flagged** — a `finish_reason` of `length` is read from the provider but not surfaced, so a cut-off answer looks complete.
- **Notification copy is English** — the reminder title, body and Android channel name are not localized yet (the in-app reminder tile is).
- **RTL code blocks** — a fenced code block inside an Arabic UI still resolves to RTL direction, so punctuation-heavy code can render awkwardly. Force it LTR if you ship Arabic to developers.
- **Backend proxy** — the recommended multi-turn proxy is **not** implemented in this repo; the app calls the provider directly using the configured base URL.
- **Analytics / crash reporting** — none. This is deliberate; see `PRIVACY.md`.
- **Splash screen** — the `flutter_native_splash` assets are generated and wired into Android/iOS/web, but the app does not navigate through a Dart splash route: the first route is `/onboarding`, or `/chat` when onboarding was already completed.
- **Release signing** — `flutter build apk --release` intentionally **fails** until you supply `android/key.properties` pointing at your own upload keystore. It will never silently fall back to the debug key.
- **Apple team** — `DEVELOPMENT_TEAM` in `ios/Runner.xcodeproj/project.pbxproj` is the literal placeholder `REPLACE_WITH_YOUR_APPLE_TEAM_ID`; replace it before any device build or archive.
- **App id** — `com.chatterboxai.app` is a placeholder. Change it to an id you own (Android `namespace` + `applicationId`, the Kotlin package directory, and the Apple bundle ids) before submitting to a store.
- **Toolchain warnings** — Flutter 3.47.5 warns that Gradle 8.14, AGP 8.11.1 and Kotlin 2.2.20 are below its *warn* floors. They are on the *error* floors, so the build works; AGP 9 is not usable yet because Flutter's Gradle plugin requires the new DSL.
- **iOS scheduling precision** — the daily reminder uses `inexactAllowWhileIdle`. Without a `flutter_timezone` dependency `tz.local` resolves to **UTC**, so the reminder repeats at a fixed UTC wall time and a DST change shifts it by the offset delta until it is rescheduled. The first scheduled instant is correct.
- **Conversation storage** — history is JSON in local preferences, capped at 100 threads. Fine at this scale; move to SQLite if transcripts grow.
- **CI builds Android only** — no iOS/macOS/web build runs in CI, so a platform-specific regression (such as the macOS sandbox entitlement) would not be caught automatically.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md) for setup, the gate commands and the code conventions of this repo.

## License

Proprietary — all rights reserved. See [LICENSE](LICENSE).

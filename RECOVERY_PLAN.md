# ChatterBox-AI-App — Recovery Plan

> **Historical document.** This records the 2026-10-21 recovery close-out and
> the remediation waves that followed it. It is no longer a plan, and it is not
> a statement of the current tree — the live state is git plus `README.md` and
> `CHANGELOG.md`.

## Status (historical): Closed Out — Phases 1-4 Complete (Release 1.0.0, 2026-10-21)

All findings raised by the original recovery pass are closed. This document is
kept as the record of what was found, what the real root cause was, and what was
actually done — it is no longer a plan.

### Changes Made

| File | Change | Status |
|---|---|---|
| `pubspec.yaml` | Pinned all deps, fixed section name, migrated lints, removed boilerplate | Done |
| `analysis_options.yaml` | `lints/recommended.yaml` → `flutter_lints/flutter.yaml` + `strict-casts` / `strict-raw-types` / `strict-inference` + 10 extra lint rules | Done |
| `lib/core/ai/` | River AI provider: model listing, chat completions, typed error taxonomy, runtime key resolution | Done |
| `lib/features/settings/` | API key / base URL / model selection, persisted via `SharedPreferences` | Done |
| `web/manifest.json`, `web/index.html` | PWA name, short name, description, theme + background `#3369FF`, page title | Done |
| `windows/runner/main.cpp`, `windows/runner/Runner.rc`, `windows/CMakeLists.txt` | Window title, resource strings, binary name | Done |
| `linux/my_application.cc`, `linux/CMakeLists.txt` | Window/header title, `BINARY_NAME` / `APPLICATION_ID` = `com.chatterboxai.app` | Done |
| `android/`, `ios/`, `macos/` | Bundle ids + display names → `com.chatterboxai.app` / "ChatterBox AI" | Done |
| `README.md`, `CHANGELOG.md`, `LICENSE`, `CONTRIBUTING.md` | Full documentation pass | Done |

### Current State (re-measured at the code tip `f129dca`, 2026-10-28)

| Check | Result |
|---|---|
| `flutter pub get` | Pass |
| `flutter analyze --no-pub` | **0 issues** |
| `flutter test --no-pub` | **925/925 pass** |
| `dart format --output=none --set-exit-if-changed lib test` | Clean (169 files, 0 changed) |
| `flutter build apk --debug --no-pub` | Pass (release is fail-closed until `android/key.properties` exists) |
| Web build | `flutter build web` produces a static SPA; hosting shapes documented in `README.md` |
| Security audit | Clean — no secrets in the tree or the git history, no debug prints, the API key lives in platform secure storage and is never compiled in |

### Findings Closure

| ID | Area | Severity | Planned action | Final status |
|---|---|---|---|---|
| CB-01 | Bundle IDs | Medium | Change `com.example.*` to unique identifier | **Done** — `com.chatterboxai.app` on Android (`applicationId` + `namespace`), iOS (`PRODUCT_BUNDLE_IDENTIFIER`) and macOS (`PRODUCT_BUNDLE_IDENTIFIER`); the Windows resource strings and the Linux `APPLICATION_ID` were updated in the same wave. |
| CB-02 | Dark mode | Low | "AI message bubble uses light color in dark mode" | **Done — re-scoped.** The original finding was mis-attributed. The real defect was the **input field's text contrast at 1.0:1** (unreadable in dark mode); that is the fix that was made. The AI bubble's light-on-dark text measures **9.7:1**, which passes WCAG AA — it is a *visual glare* issue, not a contrast failure, and is downgraded to cosmetic with no action required. |
| CB-03 | Unused asset | Low | `gpt.png` not referenced in code | **Done.** `gpt.png`, `gpt2.png` and the superseded `icon_app.png` were deleted, their dead constants removed from `AppAssets`, and `pubspec.yaml` now lists individual runtime assets instead of the whole `assets/images/` directory — so the 1024 px icon masters and the splash logo no longer ship inside the app. |
| CB-04 | Kotlin migration | Low | Migrate to Built-in Kotlin | **Done (differently).** Kotlin **2.1.0 → 2.2.20**, which is Flutter 3.47.5's hard floor — before this the Android build failed outright. The **built-in Kotlin plugin was NOT adopted**: `android/gradle.properties` still sets `android.builtInKotlin=false` and `org.jetbrains.kotlin.android` 2.2.20 is applied externally. (An earlier revision of this line wrongly claimed built-in Kotlin was applied.) |

### 2026-10-24 Audit Remediation

A follow-up audit wave hardened the chat path without changing the release
identity:

- **Streaming** — live partial text lives in `streamingAnswerProvider`; the final
  assistant message is committed once at the terminal event, so persistence is a
  single coalesced write per answer.
- **Storage** — conversations are stored per thread (`chat.conversation.<id>`)
  with an id index (`chat.conversation_ids`) and `chat.active_conversation_id`;
  the legacy `chat.conversations` array is migrated once. Still capped at 100
  threads.
- **Security** — base URLs are validated (HTTPS, non-empty host, no
  userinfo/query/fragment) and a host change requires explicit confirmation
  before the key is sent; provider error text is sanitized (control characters
  stripped, whitespace collapsed, 500-character cap); the web key store is
  memory-only.
- **AI layer** — SSE parsing is typed; client bounds are 8,000 composer
  characters, 40 history turns / 24,000 characters, and 256K characters
  streaming / 512K bytes non-streaming responses.
- **UI** — the `ChatPalette` theme extension replaces ad-hoc colors; route
  constants live in `lib/core/routing/routes.dart`; the former Gemini-branded chat
  feature was renamed `chat`.
- **Tests** — one shared `FakeAiService` and one
  `test/helpers/chat_container.dart` builder; the suite stood at 351 tests at
  the end of that wave.

### Wave 5 — final remediation (2026-10-24)

- **Clear-all** — dedicated localized copy, a confirmation step, cancellation of
  in-flight streams and a conversation epoch so a late chunk cannot repopulate a
  cleared thread.
- **Effective model** — the picker and the request resolve one effective model
  (stored selection or provider default) instead of two sources of truth.
- **Persistence** — the store keeps a storage fingerprint and saves only the
  active thread, so unrelated writes and stale fingerprints cannot overwrite the
  index.
- **Search** — conversation search caches its lowercase projection and date
  formatter instead of rebuilding both on every keystroke.
- **List** — message rows reuse their elements (keyed `ListView.builder`)
  instead of rebuilding the whole list.
- **URL** — base URLs are re-validated when read (stored, legacy or build-time)
  and again at the service boundary.
- **Transport** — response, error-body and stream byte caps, plus dedupe of the
  provider model list.
- **Key store** — a failed secure-storage write is surfaced instead of silently
  dropping the key.
- **Settings composition** — the screen receives its feature tiles from
  `app.dart`, and its sections live in `settings_sections.dart`.
- **Reminders** — `ReminderStore`, the settings provider and the tile are
  separate layers.
- **UI** — `ChatPalette` online/offline/shadow colors, pinned by contrast tests.
- **Gates (end of Wave 5)** — 351 tests, 0 analyzer issues, 98 formatted files
  with 0 changed.

### Wave 6 — final robustness (2026-10-24)

- **Transport** — non-ASCII provider error bodies are decoded with malformed
  input tolerated instead of collapsing to an empty message; non-streaming
  response bodies are read byte-bounded while being accumulated.
- **Store recovery** — a corrupt conversation id index falls back to scanning
  the per-thread keys, so the history is recovered instead of appearing empty.
- **Origin policy** — the host-change confirmation moved into
  `BaseUrlNotifier`, which returns a typed `BaseUrlSaveResult`
  (`saved` / `invalid` / `pending`), so a screen cannot bypass the policy.
- **Key store** — `keyStoreProvider` fails fast when it is not overridden in
  `ProviderScope` instead of constructing an unusable store; the unused
  `KeyStore.isPersistent` was removed.
- **Clipboard** — clipboard writes go through `ClipboardService`, so widget
  tests fake the seam instead of touching the platform channel.
- **Hydration** — startup history is decoded off the UI isolate:
  `readHydrationPayload()` hands only strings to
  `compute(decodeHydrationPayload)`, and the result is applied through
  `initialChatSnapshotProvider`.
- **Contrast** — muted foreground tokens meet WCAG AA (≥ 4.5:1) on their own
  surfaces in both themes; the System theme toggle uses the resolved brightness
  rather than the raw platform value.
- **Correctness** — message rows are keyed by message identity so duplicates and
  appended bubbles do not shift; an empty model list renders as offline with a
  retry; Settings shows the effective model; the reasoning-budget error is
  raised only for a `finish_length` stop with empty content; markdown images
  render their alt text or a localized placeholder; conversation timestamps
  honour the 12/24-hour setting; async callbacks check `mounted` before using
  `context`.
- **Repo hygiene** — `.gitattributes` normalizes the working tree to LF (CRLF
  for Windows scripts, binary for images and fonts).
- **Gates** — 433 tests, 0 analyzer issues, 114 formatted files with 0 changed.

### Wave 7 — final closure (2026-10-24)

- **Key removal** — Remove key deletes the secure value, removes the legacy
  plaintext copy and writes a tombstone; a later launch cannot re-import a
  removed key, and an existing secure key is never overwritten by an old
  plaintext value.
- **Retention** — creating a chat is refused at 100 and the Chats screen shows
  the localized limit message; no existing thread is ever deleted to make room.
- **Index repair** — a partially written conversation index is unioned with the
  valid per-thread records and repaired, so a conversation is never hidden.
- **Startup store** — one seeded store instance handles hydration and writes;
  the first save after launch only writes changed records.
- **Web zoom** — the viewport no longer blocks pinch-zoom.
- **Build hygiene** — local debug build artifacts and logs were removed; the
  README warns that `--dart-define` keys are embedded in debug kernels.
- **Structure** — the hydration codec, effective-model provider, search index,
  turn runner, SSE pump and `Message` JSON were split into focused units; the
  river tests are split by behavior and typography tokens are used throughout.
- **Gates** — 433 tests, 0 analyzer issues, 114 formatted files with 0 changed.

**Residual limitations:** no backend proxy ships; R8 shrinking/obfuscation is
disabled (Pigeon crash), so release builds are not obfuscated; on the web the
key is memory-only while conversations live in browser `localStorage` and are
XSS-extractable; release builds are not run in CI and signing is fail-closed;
Apple `DEVELOPMENT_TEAM` and the app id are placeholders; the Windows icon is
stock; there is no analytics/crash reporting, and conversation export is
clipboard-only Markdown.

### Still not branded

| Item | Why |
|---|---|
| Windows `app_icon.ico` | `flutter_launcher_icons` does not list `windows: true`, so no generator produces it. Android, iOS, web (PWA + favicon) and macOS are all generated from `assets/images/icon_app_1024.png`. |

Regenerate everything with `dart run flutter_launcher_icons` after changing the
icon master.

## Phase History

### Phase 4: Branding, Documentation & Platform Hardening (Complete)
- Web/PWA manifest + index metadata rebranded to "ChatterBox AI", `#3369FF`
- Windows and Linux window titles / resource strings rebranded
- Linux `APPLICATION_ID` and `BINARY_NAME` set to `com.chatterboxai.app`
- `analysis_options.yaml` moved to `flutter_lints` with strict analyzer settings
- `README.md` rewritten to state the real security posture, the recommended
  multi-turn backend-proxy contract and the live model list; `CHANGELOG.md`,
  `LICENSE` and `CONTRIBUTING.md` created
- CB-01 closed, CB-02 re-scoped and closed, CB-04 closed

### Phase 3: Security Audit (Complete)
- No API keys, secrets, or credentials in code
- No HTTP URLs (all HTTPS or local)
- No debug print statements
- No Firebase configuration
- `.env.example` properly documents backend requirements
- README documents security requirements for backend proxy

### Phase 2: Baseline Build + Dependency Modernization (Complete)
- Pinned all 4 unpinned dependencies
- Fixed `flutter_icons:` section name
- Migrated `flutter_lints` → `lints` (later → `flutter_lints` again in Phase 4)
- All 17 existing tests passed
- Android debug build succeeded
- 0 analyzer issues

### Phase 1: Exploration (Complete)
- 11 Dart files, ~650 lines
- Riverpod architecture (clean)
- AI feature placeholder (requires backend proxy)

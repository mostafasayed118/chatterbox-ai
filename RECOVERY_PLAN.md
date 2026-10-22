# ChatterBox-AI-App — Recovery Plan

## Status: Closed Out — Phases 1-4 Complete (Release 1.0.0, 2026-10-21)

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

### Current State (measured at HEAD)

| Check | Result |
|---|---|
| `flutter pub get` | Pass |
| `flutter analyze --no-pub` | **0 issues** |
| `flutter test --no-pub` | **205/205 pass** |
| `dart format --output=none --set-exit-if-changed lib test` | Clean (60 files, 0 changed) |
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

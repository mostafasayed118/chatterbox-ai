# ChatterBox AI — Completion Audit & Roadmap

> **ARCHIVED — historical audit snapshot from 2026-10-21.** Scores/paths below describe the pre-remediation tree; see [README.md](../../README.md) and [RECOVERY_PLAN.md](../../RECOVERY_PLAN.md) for current status.

**Date:** 2026-10-21 · **Toolchain:** Flutter 3.47.5 stable / Dart 3.13.4 (`C:\src\flutter`)
**Method:** 5 parallel audit subagents (architecture, security, platform/release, product completeness, tests/gates) + independent source verification of every high-impact claim.

> ## STATUS UPDATE — Wave 0 and Wave 1 are DONE (see `git log`)
>
> This document is the **audit that started the work**. For what is implemented
> and verified, read the commit log and `README.md`.
>
> | Wave | State | Evidence |
> |---|---|---|
> | **Wave 0** — foundation | **DONE** | `git init` + baseline (`f98db7b`); Kotlin 2.1.0 → 2.2.20 unblocked `flutter build apk`; bundle ids → `com.chatterboxai.app`; iOS 15.0 / macOS 12.0; release signing now **hard-fails** instead of debug-signing; README/CHANGELOG/LICENSE/CONTRIBUTING written; strict lints |
> | **Wave 1** — make the chat work | **DONE** | Message-order bug fixed (`messages[length-1-index]`, proven `first=903.0 second=1019.0`); River AI provider with an injectable `AiService` seam; model picker; Settings; onboarding shown once; dark-mode input contrast fixed; send/clear split into two real buttons; double-send blocked |
> | **Wave 2** — shippability | **DONE** | Conversation history persisted (JSON, capped at 100, corrupt record dropped not fatal); API key moved to platform secure storage with a plaintext→keychain migration; English + Arabic ARB with `gen_l10n`, a language switcher and RTL; opt-in daily reminder (inexact, permission on first use); CI workflow + Dependabot + PR template; `PRIVACY.md`; sharp 1024px store icon with the iOS alpha channel stripped via config. **Found and fixed an id collision** — `DateTime.now()` is millisecond-resolution on Windows, so two threads created quickly shared an id. |
> | **Wave 3** — quality net | **DONE** | **194 tests** (was 17), strict lints, format gate, CI, regression tests for every defect found in review, and the i18n migration is complete: every user-facing string comes from the ARB, with an Arabic/RTL test |
> | **Wave 4** — polish | **DONE** | streaming replies (SSE, live-verified), stop generation, markdown + LTR fenced code blocks + per-message copy, truncated-answer label, conversation search, localized reminder copy, store-ready privacy policy, CI on Android + AAB + web + macOS. Deliberately absent: analytics (privacy), conversation export, a backend proxy |
>
> **Live-verified against the real River API** (`https://api.river.ai/v1`):
> 4 models listed; `DeepSeek V4.1 Flash` → `PONG`; `GLM 5.3 Flash` → `PONG`
> with 454 chars of `reasoning_content` and 104 `reasoning_tokens`; multi-turn
> correctly recalled `Teal.` **The API key is not in the repository** — verified
> by scanning the working tree *and* the full git history.

---

## 1. Executive summary

| Dimension | Score | One-line basis |
|---|---|---|
| Architecture | **4 / 10** | Folder skeleton only. No repository/service layer, no router, no DI, no error layer. `features/auth` imports `features/chat_gemini` directly. |
| Code quality | **5 / 10** | Analyzer-clean and readable, but **zero error handling in the whole app**, a live double-send path, nested `IconButton`s, and invisible typed text in dark mode. |
| Maintainability | **3 / 10** | No git, no CI, no persistence, 37% of `lib/` never executed by any test, magic strings duplicated from production into tests. |
| Security | **6 / 10** | Client-side secret hygiene is genuinely good (zero secrets, zero network client, correct ignore rules). Store config is release-incomplete (debug-signed release, `com.example.*` IDs) and privacy governance is entirely absent. |
| Platform / release | **3.5 / 10** | Android build **fails outright**; iOS below Flutter's deployment floor and has no signing team; macOS below floor; web is the only viable target. |
| Tests & gates | **4.5 / 10** | Every claimed gate passes (analyze 0, test 17/17, format clean) — but 13 of 17 tests are widget-presence smoke, there is no CI, and the coverage gate does not exist. |
| **Product completeness** | **2.5 / 10** | A UI demo. Not one item of the README's own feature list (AI service, notifications, history) exists in code. |

**Verdict:** the app renders and the theme toggles. Everything else is decoration. The chat is **actively broken today** (see F-01), the **Android build does not compile**, and there is no AI path at all.

---

## 2. Verified baseline (re-run, not copied from docs)

| Gate | Command | Actual | Verdict |
|---|---|---|---|
| Static analysis | `flutter analyze` | `No issues found!` (5.5s) | ✅ PASS |
| Unit/widget tests | `flutter test` | `+17: All tests passed!` | ✅ PASS |
| Formatter | `dart format --output=none --set-exit-if-changed lib test` | 15 files, 0 changed | ✅ PASS |
| Tall-style formatter (Dart ≥3.7) | `dart format --language-version=3.7 lib test` | **7 of 15 files change** | ⚠️ latent |
| Coverage | `flutter test --coverage` | 60.43% of *instrumented* lines; **6 of 11 lib files never loaded** (221/590 lines = 37%) | ⚠️ partial |
| **Android release build** | `flutter build apk --debug` | **`BUILD FAILED`** — `Your project's Kotlin version (2.1.0) is lower than Flutter's minimum supported version of 2.2.20` | ❌ **BLOCKED** |
| iOS build | — | `IPHONEOS_DEPLOYMENT_TARGET = 12.0` vs Flutter 3.47.5 floor **15.0** (`darwin.dart`); no `DEVELOPMENT_TEAM` | ❌ **BLOCKED** |
| macOS build | — | `MACOSX_DEPLOYMENT_TARGET = 10.14` vs floor **12.0** | ❌ **BLOCKED** |
| Version control | `git rev-parse` | *fatal: not a git repository* | ❌ **BLOCKED** |
| CI | `.github/` | absent | ❌ absent |

---

## 3. Release blockers (must be fixed before any store submission)

| ID | Severity | Location | Problem | Fix |
|---|---|---|---|---|
| **F-01** | **Blocker** | `lib/features/chat_gemini/screens/home_screen.dart:124-127` | **Message order is inverted — the chat looks dead.** `ListView(reverse: true)` places builder index 0 at the *bottom*, but the builder reads `_messages[index]` directly, so the **newest** message renders *above* the viewport. | `_messages[_messages.length - 1 - index]` |
| **F-02** | **Blocker** | `android/settings.gradle:22` | Kotlin `2.1.0` < Flutter 3.47.5's floor `2.2.20` → `DependencyValidationException`. Android build fails today. | Bump to `2.2.20`+ (and Gradle ≥9.1 / AGP ≥9.0.1 to clear the warnings). |
| **F-03** | **Blocker** | `android/app/build.gradle:37` | Release signed with `signingConfigs.debug` — the debug key is derived from a well-known default (`androiddebugkey`/`android`), so anyone can sign an update APK Android accepts as the same app. Play rejects it. | Release keystore + `key.properties` (already gitignored at `android/.gitignore:11-13`). **Hard-fail** if absent — never fall back to debug. |
| **F-04** | **Blocker** | `android/app/build.gradle:9,24`; `ios/…/project.pbxproj:371,550,572`; `macos/Runner/Configs/AppInfo.xcconfig:11` | Bundle IDs are `com.example.chat_ai_app` (Android) and `com.example.chatAiApp` (Apple) — reserved placeholders, and they *differ from each other*. Both stores reject. | One reverse-DNS ID you own, applied to namespace + applicationId + Kotlin package dir + all Apple bundle IDs together. |
| **F-05** | **Blocker** | `ios/…/project.pbxproj:349,475,526`; `ios/Flutter/AppFrameworkInfo.plist:24` | iOS deployment target `12.0` < Flutter floor `15.0`. | 15.0 in all 3 configs + the plist. Note `.metadata:45` marks the pbxproj `unmanaged_files`, so `flutter create .` will **skip** it — hand-edit. |
| **F-06** | **Blocker** | `ios/…/project.pbxproj` (no `DEVELOPMENT_TEAM`) | No signing team → no device build, no archive, no submission. | Set `DEVELOPMENT_TEAM` for Runner + RunnerTests; register the App ID. |
| **F-07** | **Blocker** | repo root | **No `.git` directory.** No history, no rollback, `.gitignore` is inert, CI impossible. | `git init` + baseline commit **before** any other change. |
| **F-08** | **Blocker** | `macos/…/project.pbxproj:464,546,596` | macOS target `10.14` < Flutter floor `12.0` → macOS build fails. | 12.0 in all 3 configs. |

---

## 4. P0 — the three things between this and a working product

### 4.1 The chat is broken (highest severity of all findings)

Empirically verified with a throwaway widget test (since deleted):

```
PROBE userY=466.0  aiY=330.0   →  newestIsBelow = false
PROBE reverseList firstY=580.0  thirdY=540.0   →  reverse:true puts index 0 at the BOTTOM
```

The user sends a message, the AI reply renders 136 px *above* it and off-screen, and the viewport stays pinned to the oldest message. **Every message sent appears to do nothing.** One line fixes it: `home_screen.dart:127` → `_messages[_messages.length - 1 - index]`.

### 4.2 There is no AI path at all

`home_screen.dart:37-51` sleeps 500 ms and appends a hardcoded *"AI chat is temporarily unavailable"* string — rendered as a **normal AI bubble**, indistinguishable from a real reply. There is no HTTP client in `pubspec.lock` at all.

Missing, in order:
- `core/network/api_client.dart` (Dio ^5.x — base URL, timeouts, interceptors) and `core/network/api_config.dart` (`String.fromEnvironment('API_BASE_URL')`).
- `features/chat_gemini/data/chat_repository.dart` — an **injectable seam**. Without it the send flow is untestable and the widget must be rewritten the day the proxy lands.
- **A multi-turn contract.** The documented payload is single-turn (`README.md:26-35`: `{"message": "..."}`). A chat app that only sends the last turn cannot hold a conversation and cannot be billed per thread. Redefine to `{conversationId, messages:[{role,content}], model?}` → `{reply, conversationId, usage}`.
- **An error taxonomy.** `README.md:33-35` defines a flat `{error: string}`. Map status → `auth | rateLimit | validation | network | unknown`.
- **Streaming, stop, retry, regenerate, copy** — the core loop of an AI chat.
- **A real `Message` model.** `message.dart:1-6` has only `text` + `isUser`: no `id`, role, timestamp, status, no `==`/`hashCode`, no `copyWith`.

### 4.3 There is zero error handling

`try`/`catch` count across all of `lib/` = **0**. `ScaffoldMessenger` count = **0**. `SafeArea` count = **0**.

The moment a real backend call lands, a network error escapes as an unhandled async error, `_isLoad` stays `true` → the spinner spins forever, the field never clears, and the user sees nothing. A failed request must be **visible and recoverable**.

### 4.4 Other P0 defects

| ID | Location | Defect | Fix |
|---|---|---|---|
| P0-a | `home_screen.dart:216` + `app_theme.dart:139` | **Typed text is invisible in dark mode.** Input fill = `greyColor #3E3E3E` and the text style also = `greyColor #3E3E3E` → **contrast 1.0:1**. Hint 2.3:1, send icon 2.3:1 (need 4.5:1 / 3:1). | Set an explicit `fillColor` on the field and a text colour with ≥4.5:1. Root cause: `_inputDecorationTheme` (`app_theme.dart:35`) parameterises only `fillColor` and hardcodes `hintStyle`. |
| P0-b | `home_screen.dart:227-237` | **Double-send.** The send button's `onPressed` stays live while `_isLoad` is true (the spinner only replaces its `icon`), and `_messageController.clear()` runs *after* the await (`:53`). Two taps in 500 ms → duplicate messages **and duplicate backend billing**. | `onPressed: _isLoad ? null : ...`; clear the controller in the same `setState` that appends the user message. |
| P0-c | `home_screen.dart:225-254` | **Send and clear share one button.** `Icon(Icons.send)` is *not* a button (it is decorative, inside the clear button's parent `IconButton`). The destructive broom has **no Semantics label** while the outer is labelled `'Send message'` → TalkBack announces clear-all as "Send message". No 48 dp target for send. | Two sibling `IconButton`s (clear + send), each with its own `Semantics` label and `tooltip`. |
| P0-d | `app.dart:22` | **Onboarding shows on every cold start.** `home: const OnboardingScreen()` is unconditional; no skip-once flag, no `shared_preferences` in `pubspec.yaml`. | Persist `onboardingCompleted`; route returning users straight to chat. |
| P0-e | `app.dart:16-23`; `pubspec.yaml:10-16` | **English-only, no RTL, no `flutter_localizations`/`intl`.** The owner is Arabic-speaking; an AR market needs AR + RTL + Arabic-Indic numerals. | `flutter_localizations` + `intl`, ARB files, `flutter: generate: true`, `supportedLocales` + `localizationsDelegates`. |
| P0-f | `home_screen.dart:19` | Chat state is widget-local, so there is **no testable seam** for the send flow. | Riverpod `Notifier` holding an immutable `List<Message>` + a status enum. |
| P0-g | `home_screen.dart:19` | **No persistence.** `_messages` is memory-only. Every launch loses the conversation. | `shared_preferences` for prefs; `sqflite`/`hive_ce` for transcripts. |

---

## 5. P1 — blocks being shippable

| ID | Area | Gap | Fix |
|---|---|---|---|
| P1-a | Release identity | Bundle IDs are placeholders (F-04) + iOS deployment target + no team + no `ITSAppUsesNonExemptEncryption` in `ios/Runner/Info.plist` (App Store Connect re-asks export compliance on every upload). | See §3. |
| P1-b | Privacy | **No privacy policy, no consent surface, no data-retention statement, no report/abuse mechanism.** An AI chat app collecting message content triggers Play's mandatory privacy policy + Data Safety declaration and Apple's privacy labels. | `PRIVACY.md` + hosted URL; a consent step naming the AI processor and retention window; a `/report` affordance. |
| P1-c | Android hardening | No `android:allowBackup="false"` (the first persisted chat/token store becomes auto-backed-up to the user's Google account by default); no `usesCleartextTraffic="false"` + `networkSecurityConfig`; no `isMinifyEnabled`/`shrinkResources` (the proxy's endpoint contract and request shape are trivially extractable). | Add the manifest flags + `res/xml/network_security_config.xml`; enable R8/minify; build with `--obfuscate`. |
| P1-d | Store metadata | `pubspec.yaml:2` description is *"A new Flutter project."*; `web/manifest.json` + `web/index.html` still say `chat_ai_app`; `ios/Runner/Info.plist:8` says *"Chat Ai App"* while Android says "ChatterBox AI"; PWA theme is stock Flutter blue `#0175C2` vs the brand `#3369FF`. | Unify all display names and the brand colour. |
| P1-f | Icons & splash | **The 1024×1024 store icon is a 6.2× upscale of a 166 px raster** (`pubspec.yaml:21` → `assets/images/icon_app.png`) → soft/aliased at store size. Web + macOS icons were never generated (still the stock Flutter mark). Android 12+ `windowSplashScreenBackground`/`AnimatedIcon` are not configured — the brand `#3369FF` appears **nowhere** under `android/`. | Author a ≥1024×1024 master PNG; re-run `flutter_launcher_icons` with `web: true, macos: true`; re-run `flutter_native_splash` and assert `values-v31/styles.xml` gains the entries. |
| P1-g | CI | **No `.github/`.** Nothing enforces analyze/test/build/format, so every blocker above can silently regress. | `analyze → format check → test --coverage → build apk` on every push, plus a release workflow. |
| P1-h | Lint strictness | `analysis_options.yaml` includes only `package:lints/recommended.yaml` (60 core-Dart rules). **No `avoid_print`, `prefer_const_constructors`, `require_trailing_commas`, `use_build_context_synchronously`, `strict-casts`, `strict-raw-types`.** The `linter: rules:` block is an empty no-op. | `include: package:flutter_lints/flutter.yaml` + a real rules block + `analyzer: language: strict-*`. |
| P1-i | Dependencies | `flutter_riverpod 2.6.1` → **3.4.3 (major)** available; `cupertino_icons 1.0.9` → 2.0.0 and **completely unused**; 19 transitive deps locked old. `flutter_launcher_icons` + `flutter_native_splash` are **build-time CLI tools sitting in runtime `dependencies`**, dragging ~13 packages into the shipped graph. | Move both to `dev_dependencies`; drop `cupertino_icons`; plan the Riverpod 3 / `Notifier` migration (`StateNotifier` is deprecated in Riverpod 3). |
| P1-j | SDK constraint | `pubspec.yaml:8` `sdk: ^3.5.0` admits Dart 3.5, but `home_screen.dart:198` uses `Color.withValues(alpha:)` (needs ≥3.6). It also keeps the formatter on the pre-3.7 *short* style, hiding the 7-file tall-style drift. | `sdk: ^3.7.0`+ and reformat. |
| P1-k | Notifications | README promises a "daily reminder"; nothing exists. Android 13+ needs `POST_NOTIFICATIONS` + a runtime request, and scheduling needs `coreLibraryDesugaring`. **Avoid exact alarms** — they need `SCHEDULE_EXACT_ALARM` + Play Store justification. | `flutter_local_notifications` + desugaring + `AndroidScheduleMode.inexactAllowWhileIdle`. |
| P1-l | Offline / false signal | The green "Online" chip (`home_screen.dart:85-100`) is a **hardcoded dot that says nothing about the backend** — a false signal. | Derive it from the last request outcome; `connectivity_plus` if you want the radio state. |
| P1-m | Client-side limits | No max message length, no client-side rate limit. | Cap the field (~2000 chars) and add a cooldown; the server must still enforce (README:37 asks for it). |
| P1-n | Legal & docs | No `LICENSE` (although `README.md:64-66` claims "All rights reserved"), no `CHANGELOG.md`, no `CONTRIBUTING.md` (README:60-62 references a PR flow that is impossible without git), no `.editorconfig`. | Add them, or correct the README. |

---

## 6. P2 — polish

- **Empty state.** An empty chat renders zero items (`home_screen.dart:122-188`) — the first screen after onboarding is a blank rectangle. Add a welcome state with example prompts.
- **No markdown / code blocks / copy button.** AI replies are one `Text` (`:158-171`). Code answers are the main reason people use an AI chat app. (`flutter_markdown_plus` — the original `flutter_markdown` is unmaintained.)
- **No loading skeleton, no scroll-to-bottom, no haptics, no `AnimatedList`.** The spinner replaces the composer controls (`:233-237`), reading as a blocked input.
- **Typography is decorative.** `FontSize.standard/extraLarge/extraExtraLarge` are **unused**, while screens hardcode 13/14/20/23 px (`:164, :217, :77`, `onboarding_screen.dart:27`). 13 px is below the app's own 14 px floor.
- **Layout.** Bubble width is hardcoded `MediaQuery.size.width * 0.7` (`:142-143`); each bubble is a `ListTile` (`:130-184`) → default 16 px horizontal + 56 px minimum row height around every bubble; the AI avatar sits to the **right** of a left-aligned AI bubble (`:173-180`).
- **Dark-mode AI bubble.** Fill is hardcoded `whiteLightColor #F4F4F4` in *both* themes (`:148`) → a glaring white block on the black scaffold. (Text contrast inside it is fine at 9.7:1 — this is a *visual* issue, not the contrast bug CB-02 describes.) `AppColors.greyBlueColor #292D32` is unused and is clearly the intended dark bubble colour.
- **Splash never renders.** `flutter_native_splash` is a dependency but `main.dart` never calls `FlutterNativeSplash.ensureInitialized()`, and `WidgetsFlutterBinding.ensureInitialized()` is absent.
- **No analytics / crash reporting.** You cannot tell whether the chat is failing for real users.
- **Dead code.** `AppStrings.chat` and `AppStrings.settings` (referenced 0 times) hint at a bottom nav that was never built; `gpt.png` is unreferenced but still shipped (`pubspec.yaml:37` declares the whole folder); `lib/core/service/` is an **empty abandoned directory**.
- **Mixed import styles** — 7 relative imports alongside 12 `package:` imports, inside the same files.
- **`stk.log`** (1.5 MB Flutter tool log) sits at the repo root (gitignored, but shouldn't be there).

---

## 7. Test reality

17 tests, and **13 of them are widget-presence smoke** ("does an icon exist"). Real gaps:

- **No behavioural test exists** — no test types a message, taps send, asserts a reply, exercises the clear button, or exercises the validator.
- **No test loads `MyApp`** — all 6 `home_screen_test.dart` tests pump a bare `MaterialApp()` with no `theme:`/`darkTheme:`, so `app_theme.dart` (140 lines) has **zero coverage**. That is exactly why the invisible-dark-mode-text bug is invisible to the suite.
- **5 assertions bind to hardcoded literals** (`'ChatterBox AI'`, `'Online'`, `'Your AI Assistant'`, `'Using this app'`, `'Continue'`) while `AppStrings` — the actual source of truth — has **0 references in `test/`**. Renaming any string silently breaks 5 tests.
- **`commons.dart` navigation: 0% coverage.** `onboarding_screen_test.dart` asserts Continue *exists* but never taps it.
- `message_test.dart` = 4 tautologies on a 2-field POJO. `theme_notifier_test.dart` instantiates `ThemeNotifier()` directly, **bypassing the provider** (0 `override` hits repo-wide) — the Riverpod wiring is untested.
- No goldens, no mocks, no fakes, no `test/helpers/`, no `integration_test/`, no `pumpAndSettle`, no `fakeAsync`.

---

## 8. Recommended execution order

**Wave 0 — Foundation (unblocks everything else; ~1 day)**
`git init` + baseline commit · bump Kotlin/Gradle/AGP · iOS + macOS deployment targets · bundle IDs · release signing · `LICENSE`/`CHANGELOG` · delete `stk.log`.

**Wave 1 — Make the chat work (the actual product; ~3 days)**
Fix the reversed message order (F-01) → extract `AiService`/`ChatRepository` behind a Riverpod provider → HTTP client + `API_BASE_URL` → real multi-turn contract → `try/catch/finally` + typed error surface → `ChatNotifier` with immutable messages → streaming/stop/retry/copy → dark-mode input contrast → split send/clear buttons → disable double-send.

**Wave 2 — Shippability (~2 days)**
`shared_preferences` + conversation persistence · onboarding skip-once · settings screen · i18n (AR + RTL) · SafeArea · privacy policy + consent · Android backup/cleartext/minify hardening · `ITSAppUsesNonExemptEncryption` · store metadata + 1024px icon + splash regen.

**Wave 3 — Quality net (~2 days)**
CI workflow · strict lints · `flutter_lints` · replace magic-string assertions with `AppStrings` · behavioural tests for every user-visible flow · `test/helpers/pump_app.dart` · coverage gate ≥70% · `integration_test/` smoke · golden tests for both themes.

**Wave 4 — Polish (~2 days)**
Markdown + code blocks · empty state · skeleton · scroll-to-bottom + haptics · typography tokens · bubble layout · dark-mode surface tokens · notifications · analytics · dead code removal · tall-style reformat.

---

## 9. What is already correct (verified — do not "fix" these)

1. **No hardcoded secrets anywhere.** Swept every `.dart/.yaml/.json/.xml/.plist/.gradle/.properties/.kt/.swift/.html/.lock` for `AIza…`, `sk-…`, `ghp_…`, `AKIA…`, JWTs and PEM private keys → **zero hits**. `.env.example:9` holds only a placeholder.
2. **No network client exists at all** — the README's "no API keys in client" claim is *structurally* enforced, not merely documented.
3. `.gitignore:46-48` correctly ignores `.env`/`.env.*` and re-includes only `.env.example`; `android/.gitignore:6,11-13` covers `local.properties`, `key.properties`, `*.keystore`, `*.jks` — and none exists on disk.
4. iOS ATS is enforced — no `NSAllowsArbitraryLoads`, no `NSAppTransportSecurity`. No `print()`/`debugPrint` anywhere in `lib/`.
5. **No `buildConfigField`** anywhere → no secret can be baked into `BuildConfig` inside the APK.
6. Only one exported component (`MainActivity`, must be exported for the LAUNCHER filter). Sole permission is `INTERNET`.
7. Release is **not** debuggable — no `android:debuggable` in the main manifest.
8. `web/index.html:105` uses `flutter_bootstrap.js`, not the deprecated inline loader — CSP-friendly.
9. **Version consistency across all platforms** — `pubspec.yaml:5` `1.0.0+1` → Android `versionCode/Name` → iOS `$(FLUTTER_BUILD_NAME)`/`$(FLUTTER_BUILD_NUMBER)` → macOS. **No drift.**
10. `WidgetsFlutterBinding` disposal is correct: `TextEditingController` disposed (`:25`), `super.dispose()` ordering right, and the `mounted` guard (`:41`) is correctly placed **before** the `setState` (`:43`).
11. `_formKey` and `_isLoad` are both genuinely used — not dead.
12. `WidgetStatePropertyAll` (M3, not the deprecated `MaterialStatePropertyAll`) and `withValues` are the modern APIs.
13. `themeProvider` as a non-autoDispose root provider is correct for an app-scoped setting.
14. Android launcher icons **were** genuinely generated (byte-identical across platforms at equal dimensions), and the splash **was** generated from `logo.png` and wired into iOS + web.
15. Desktop targets have **real** project files (current CMake), not broken boilerplate.

---

*Audit performed read-only. One temporary widget-test probe was created to verify F-01 empirically and has been deleted; `coverage/` was removed; `analysis_options.yaml` was restored to its original 4-line content (Flutter 3.47 auto-injects an `analyzer: exclude:` block on every `flutter pub get`).*

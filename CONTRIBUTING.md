# Contributing to ChatterBox AI

## Setup

Requires Flutter **3.47.5** / Dart **3.13.4** (or a compatible newer stable).

```bash
flutter pub get
```

## Run

```bash
flutter run
```

With an API key for local development (never commit one):

```bash
flutter run --dart-define=RIVER_API_KEY=<your-key>
```

To point the app at a local backend proxy instead of the provider:

```bash
flutter run --dart-define=RIVER_API_KEY=<your-key> --dart-define=RIVER_BASE_URL=https://localhost:8787/v1
```

You can also paste the key into the app's **Settings** screen at runtime — it is
stored in platform **secure storage** (Android Keystore-backed / iOS Keychain)
on your own device, never in plaintext preferences.

The rewritten core is on by default. To run the pre-rewrite path for rollback
(the old `AiService`, prefs storage and fixed limits), build with:

```bash
flutter run --dart-define=USE_NEW_AI_CORE=false --dart-define=USE_NEW_STORAGE=false
```

## Test

```bash
flutter test
```

## Gates

Run all six before you open a pull request. CI runs the analyzer, the full suite,
the generated-code check and the format check; the boundary test and the scale
sweep are covered inside `flutter test` rather than as their own CI steps.

```bash
flutter analyze --no-pub
flutter test --no-pub
flutter test test/architecture/layer_boundaries_test.dart
flutter test test/ui/scale_overflow_test.dart
dart run build_runner build
git diff --exit-code
dart format --output=none --set-exit-if-changed lib test
```

The Drift schema lives in `lib/core/storage/data/database/`; `app_database.g.dart`
is committed. Host tests use `package:sqlite3`'s native assets, so no Windows
DLL setup is required; `test/support/sqlite_test_bootstrap.dart` stays as the
single host hook.

`dart format .` is NOT the gate: the repo-wide form treats the dev-only scripts
in `tool/` differently, and `tool/**` is excluded from analysis.

`flutter analyze` must report **0 issues**, the full suite must stay green
(**1227/1227 tests**), and the format gate must be clean — it covers **307 files**
and fails if any file would be reformatted. The boundary test is the reference
gate for the layer rule below: it fails on any violation and has no exemptions.
The two fit tests in `test/ui/text_fit_test.dart` load the Flutter SDK's Roboto
from `bin/cache/artifacts/material_fonts`; run `flutter precache` if that cache is
missing.

Every layout must survive **320dp** wide at **`textScaler` 2.0** in English and
Arabic. `test/ui/scale_overflow_test.dart` is the net: it renders the nine probed
surfaces at 320×640, 360×640 and 360×780 in both locales at scale 1.0 and 2.0, and
fails on any thrown exception, a `RenderFlex` overflow in particular; primary-action
visibility is pinned by the per-surface tests. An overflow there is a bug, not a
rough edge.

## Code conventions

- **State management: Riverpod.** App state lives in `Notifier` /
  `NotifierProvider` / `FutureProvider` declarations, never in
  `setState`-heavy widgets. `ProviderScope` is the only place that reads
  dependencies outside the widget tree. The `sharedPreferencesProvider` is
  overridden at boot by `BootstrapResult.overrides`, applied by the
  `ProviderScope` in `app/shell/boot_loader.dart`, so every consumer can read
  preferences synchronously and tests can inject an in-memory implementation.
- **Use `package:` imports.** Import across package boundaries as
  `package:chat_ai_app/...`, never with a relative path. Inside a folder, plain
  relative imports are fine.
- **One feature per folder.** `lib/features/<feature>/` holds the screens and
  models for that feature only; shared code that is not feature-specific lives
  in `lib/core/`. Keep feature folders independent of each other — if two
  features need the same code, it belongs in `lib/core/`.
- **The chat `Message` model lives in
  `lib/features/chat/domain/entities/message.dart`.** It is a chat-domain type:
  chat persistence and presentation import
  `package:chat_ai_app/features/chat/domain/entities/message.dart` instead of
  redefining a message type. Other features must not import it — expose what
  they need behind a port.
- **Store providers live with their owner.** `sharedPreferencesProvider` is in
  `lib/core/presentation/providers/storage_providers.dart`, the key-store
  providers in `lib/core/presentation/providers/key_store_providers.dart`, and
  `conversationStoreProvider` in
  `lib/features/chat/presentation/providers/conversation_providers.dart`.
  Features read them through Riverpod instead of constructing stores.
- **Respect the layer rule.** `presentation/` may not import `data/`; only
  `app/` constructs adapters. New ports go in `domain/ports` and are overridden
  in `app/di/app_overrides.dart` or `BootstrapResult.overrides`. The rule is
  enforced by `flutter test test/architecture/layer_boundaries_test.dart`, which
  has no allow-list: a violation fails the build.
- **Route constants live in `lib/core/routing/routes.dart`.** Do not hardcode route
  strings in widgets or providers.
- **Streaming is split from committed state.** Live partial text belongs in
  `streamingAnswerProvider`; only the terminal event appends the final assistant
  `Message` and triggers one persistence write. Do not persist per chunk.
- **Chat colors come from `ChatPalette`.** Chat widgets read
  `Theme.of(context).extension<ChatPalette>()` (or `ColorScheme`) rather than
  hardcoding hex values, so light and dark stay in sync.
- **Tests share one fake and one harness.** Use the shared `FakeAiService` and
  the `test/helpers/chat_container.dart` builder instead of defining per-file
  fakes or bespoke `ProviderScope` trees.
- **AI access goes through `lib/core/ai/`.** Never call `http` directly from a
  screen. The default path sends `AiRequest`s through `AiGateway` and maps
  failures to `AiErrorKind`; the flag-off path keeps `AiService` and
  `AiErrorType`. New settings go through `AdvancedSettings` rather than adding a
  new hardcoded constant.
- **No secrets in code.** API keys are runtime input or `--dart-define` values.
  Never commit a key, a `.env` file with real values, or a key in a
  `--dart-define` baked into a distributed build.
- **Format before you commit.** `dart format lib test` — the gate enforces it.
- **Prefer `const`.** Widget constructors and local declarations that can be
  `const` should be, and `avoid_print` is on: use `debugPrint` for diagnostics.

## Commit messages

Short, imperative subject line, one logical change per commit:

```
fix(chat): surface provider errors instead of disabling the composer
feat(settings): add runtime base-URL override
```

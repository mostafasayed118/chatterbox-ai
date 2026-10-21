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
flutter run --dart-define=RIVER_API_KEY=<your-key> --dart-define=RIVER_BASE_URL=http://localhost:8787/v1
```

You can also paste the key into the app's **Settings** screen at runtime — it is
stored in `SharedPreferences` on your own device.

## Test

```bash
flutter test
```

## Gates

Run all three before you open a pull request. They are the same gates CI runs:

```bash
flutter analyze
flutter test
dart format --output=none --set-exit-if-changed .
```

`flutter analyze` must report **0 issues** and the format gate must be clean
(the check fails if any file would be reformatted).

## Code conventions

- **State management: Riverpod.** App state lives in `Notifier` /
  `NotifierProvider` / `FutureProvider` declarations, never in
  `setState`-heavy widgets. `ProviderScope` is the only place that reads
  dependencies outside the widget tree. The `sharedPreferencesProvider` is
  overridden in `main()` so every consumer can read preferences synchronously
  and tests can inject an in-memory implementation.
- **Use `package:` imports.** Import across package boundaries as
  `package:chat_ai_app/...`, never with a relative path. Inside a folder, plain
  relative imports are fine.
- **One feature per folder.** `lib/features/<feature>/` holds the screens and
  models for that feature only; shared code that is not feature-specific lives
  in `lib/core/`. Keep feature folders independent of each other — if two
  features need the same code, it belongs in `lib/core/`.
- **AI access goes through `lib/core/ai/`.** Never call `http` directly from a
  screen. Provider calls go through `AiService`; failures are mapped to an
  `AiErrorType` instead of raw exceptions.
- **No secrets in code.** API keys are runtime input or `--dart-define` values.
  Never commit a key, a `.env` file with real values, or a key in a
  `--dart-define` baked into a distributed build.
- **Format before you commit.** `dart format .` — the gate enforces it.
- **Prefer `const`.** Widget constructors and local declarations that can be
  `const` should be, and `avoid_print` is on: use `debugPrint` for diagnostics.

## Commit messages

Short, imperative subject line, one logical change per commit:

```
fix(chat): surface provider errors instead of disabling the composer
feat(settings): add runtime base-URL override
```

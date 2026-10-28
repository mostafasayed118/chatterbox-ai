# Layered restructure — migration log

Baseline (2026-10-28, HEAD after Task 1 at `41230ad`):

| Gate | Result |
|---|---|
| `flutter analyze --no-pub` | 0 issues |
| `flutter test --no-pub` | 942 passed |
| `dart format --output=none --set-exit-if-changed lib test` | clean |

| Wave | Commit | Analyze | Tests | Allow-list rows | Notes |
|---|---|---|---|---|---|
| W0 | `41230ad` + `187b87f` | 0 | 942 | 0 | harness + baseline; the log itself is the docs-only `187b87f` |
| W1 | `1ed302f`..`c393eec` | 0 | 942 | 4 | theme/colors -> `core/presentation/theme`; crypto -> `core/data/crypto`; key store split into port + adapters; provider declarations -> `core/presentation/providers`; `conversationCipherProvider` -> `app/di`; `keyPreferencesProvider` is a throwing port installed by boot |

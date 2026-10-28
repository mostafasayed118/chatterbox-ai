# Layered restructure — migration log

Baseline (2026-10-28, HEAD after Task 1 at `41230ad`):

| Gate | Result |
|---|---|
| `flutter analyze --no-pub` | 0 issues |
| `flutter test --no-pub` | 942 passed |
| `dart format --output=none --set-exit-if-changed lib test` | clean |

| Wave | Commit | Analyze | Tests | Allow-list rows | Notes |
|---|---|---|---|---|---|
| W0 | `41230ad` | 0 | 942 | 0 | harness + baseline; this log lands in a docs-only commit on top |

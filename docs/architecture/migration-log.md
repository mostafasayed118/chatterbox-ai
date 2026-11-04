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
| W2 | `2f4aea6` + `fd308c1` | 0 | 942 | 4 | `core/ai` -> domain/data/presentation; `api_config` -> domain; `aiServiceFactoryProvider` overridden in `app/di/app_overrides.dart`; the `export base_url` hack is gone |
| W3 | `beb787b`..`4ffacd4` | 0 | 943 | 8 pairs / 3 importers | chat entities/data/domain/presentation; the key guard test is the +1; `ConversationService` + `ConversationWriter` + `ChatState` + `ChatHistoryWindow` are domain; `ChatMigrationTile` is injected at the app root so settings never imports chat |
| W4 | `a359c26` + `fa04d8e` | 0 | 945 | 0 | notifications split (reminder-key guard is the +1); recovery split with one shared dialog (dialog guard is the +1); web gate -> `app/shell`; `ConversationKeyVerifier` removes chat key names from recovery; allow-list empty |
| W5 | `e3298ab` + `37d7bcb` + `47c0620` | 0 | 946 | 0 | auth/settings -> presentation; boot split into `app/bootstrap` + `app/shell` (composition-root test is the +1, and the pre-existing boot<->gate cycle is gone); listeners/routing grouped |
| W6 | `07e78ec` + this commit | 0 | 946 | 0 (file deleted) | test tree mirrored then the allow-list deleted: `findViolations(graph)` is the only form and the harness has no exemption path; README `## Project structure` checked against `git ls-files lib` (43 tracked dirs, 0 unrepresented, 0 aspirational nodes); CONTRIBUTING gains the boundary test in the gate list plus the layer rule; stale `app/routes.dart` rewritten to `app/routing/routes.dart` in README/CONTRIBUTING/RECOVERY_PLAN; no `lib/` change |

**Final state at W6:** `flutter analyze --no-pub` 0 issues, `flutter test --no-pub`
**946 passed**, `dart format --output=none --set-exit-if-changed lib test` clean
over 200 files. That is **+4 against the 942 baseline** (W3 key guard +1, W4
reminder-key and shared-dialog guards +2, W5 composition-root guard +1), and **0
against W5** — W6 swapped one harness test for the no-exemption test instead of
deleting coverage. No existing test was skipped or removed.

## Core rewrite — Phases 0–2 (branch `rewrite/core`)

- **Baseline:** `b845e99` (after the rewrite plan), **1027 tests**.
- **Commits:** `0360ab5` (workspace ignore) through the close-out commit; the
  phase commits are `e9efe4c` … `ead634f`.
- **Spec:** `docs/superpowers/specs/2026-11-04-core-rewrite-design.md`.
- **Plan:** `docs/superpowers/plans/2026-11-04-core-rewrite-foundation-ai-storage.md`.

**Landed**

- Drift/SQLite schema, generated code and CI generated-code gate.
- Per-field AES-256-GCM (`FieldCipher`) with per-row AAD.
- Encrypted paginated repository, summary pages and typed storage failures.
- One-shot SharedPreferences → Drift migration with SHA-256 verification,
  encrypted `legacy_backup` and metadata hashes.
- Boot bridge: `RepositoryConversationStore` keeps the pre-rewrite chat
  controller working on top of the repository; `useNewStorage` is on by default
  for native builds, web keeps the prefs store.
- New AI core: `AiGateway`, typed errors, SSE parser, retry/`Retry-After`,
  context budget, model catalog and parity harness; `useNewAiCore` is on, but
  the chat controller still consumes the legacy `AiService` until Phase 4.

**Measured gates at close-out**

| Gate | Result |
|---|---|
| `dart format --output=none --set-exit-if-changed lib test` | clean, 259 files |
| `flutter analyze --no-pub` | 0 issues |
| `flutter test --no-pub` | **1122/1122 passed** (+95 over baseline) |
| `dart run build_runner build` + `git diff --exit-code` | no generated diff |
| `flutter build apk --debug --no-pub` | success |
| `flutter build web --no-pub` | success |
| `test/architecture/layer_boundaries_test.dart` | passes |

**Deferred by ruling**

- Paginated conversation UI: the old controller needs the full list, so the boot
  bridge loads all threads. Lazy page UI and message-level paging move to the
  Phase-4 plan.
- Chat controller migration from `AiService` to `AiGateway`, the input pipeline
  (images/PDF/text/audio/video), and the Advanced settings screen are separate
  plans (spec §10).
- The synchronous bounded search in the repository can move to a worker isolate
  if the Phase-4 performance gate shows jank.


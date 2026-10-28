# Layered architecture — ratified deviations

- **Date:** 2026-10-28
- **Status:** ratified in the whole-branch review and its fix wave
- **Spec:** `docs/architecture/2026-10-28-layered-architecture-design.md`

The campaign kept the target shape from the spec. The items below are the places where the
implementation deliberately differs from the first draft, or where a reviewer needs the reason
a rule reads the way it does. Each one is either encoded in `test/architecture/import_graph.dart`
or in the spec section named next to it.

| # | Deviation | Why |
|---|---|---|
| 1 | `core/utils/` is importable from `domain/`, `data/` and `presentation/` | It holds only pure, dependency-free helpers (`app_assets.dart`, `debug_log.dart`); it imports nothing and cannot create a cycle. R3 lists it explicitly and the engine states the allowance once. |
| 2 | New rule **R9**: `features/**` must not import `app/**` | Only `app/` composes features. The reverse edge existed only so recovery presentation could test the boot cipher for `== null`; it is now `conversationsEncryptedProvider` in `core/presentation/providers/storage_providers.dart` (a `bool`), so features never import the composition root. |
| 3 | Violations report `file -> import`, not `file:line` | The allow-list keyed on the exact importer/target pair, and the equality check still does. A line number changes with every unrelated edit above the import and would make rows go stale for no reason. The rule is included in brackets, e.g. `a.dart -> b.dart [R5]`. |
| 4 | The allow-list was allowed to grow mid-wave when each added row was exact and annotated with the wave that clears it | Fixing a row's cause often belonged to a later task's file. The alternative was a behaviour change outside the wave's scope. The list was deleted in W6; a stale row always failed, so no row could rot. |
| 5 | +4 guard tests landed during W1-W6, +3 in the review fix wave: **942 -> 949** | The count guard means "no test lost", not "the count is frozen". The additions are named guards: chat key literals (+1), reminder key literals (+1), one shared recovery dialog (+1), composition-root resolution (+1), dialog busy state (+1), R9 (+1), `core/utils` allowance (+1). No existing test was skipped, deleted or weakened. |
| 6 | The migration banner keeps its original position at the top of Settings, and the shared dialog keeps its pre-KDF busy feedback | Moving the banner into `extraTiles` demoted a failure notice below the whole settings form. `SettingsScreen` now takes `headerTiles` (default empty) so the app root can inject `ChatMigrationTile()` above the API-key section while settings still imports nothing from chat. Likewise `RecoveryCodeDialog` awaits `SchedulerBinding.instance.endOfFrame` after `setState` and disables the field and both actions while `onSubmit` runs, so the KDF never looks like a frozen UI. |
| 7 | `auth` and `settings` are presentation-only | A one-boolean onboarding flag and a locale string do not earn a `domain/`/`data/` pair. The rules apply to layers that exist; adding empty folders would violate the "no empty folders" goal. |
| 8 | `app/` is the composition root and is exempt from R6 | R6 exists to stop presentation/data layers from constructing adapters. `app/` is the one place allowed to import `*/data/**` and wire ports to adapters (`app/di/app_overrides.dart`, `BootstrapResult.overrides`); making it obey R6 would leave nothing able to compose the app. |

## Current gate facts

- `flutter analyze --no-pub`: 0 issues.
- `flutter test --no-pub`: **949 passed** (942 W0 baseline + 7 authorized guards).
- `dart format --output=none --set-exit-if-changed lib test`: clean.
- `test/architecture/layer_boundaries_test.dart`: passes with no allow-list file, and fails on
  an empty graph instead of passing vacuously.

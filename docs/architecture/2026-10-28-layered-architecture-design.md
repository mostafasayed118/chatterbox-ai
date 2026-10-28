# Layered architecture restructure — design

- **Status:** approved in chat, awaiting spec review
- **Date:** 2026-10-28
- **Scope:** `lib/` and `test/` only. No behavior change. No new dependencies.
- **Decision:** feature-sliced Clean Architecture (layers inside each feature), enforced by a boundary test.

## 1. Context

`lib/` is 80 Dart files / 12,554 lines (excluding 1,600 generated l10n lines). The app already
has a feature-first shape (`lib/features/*`), a shared `lib/core/*`, and a clean dependency
direction: **`core/` imports zero `features/` files, and no feature imports another feature**
(verified with a recursive import scan). What it does not have is a *layer* boundary inside a
feature or inside `core`, and the folder shapes are inconsistent:

- `features/chat` uses `providers/ screens/ widgets/`; `features/settings` puts one provider at
  the feature root; `features/notifications` and `features/recovery` are flat.
- `lib/app/boot.dart` (803 lines) mixes bootstrap orchestration, `BootLoader`,
  `_StartupErrorScreen` and `_RecoveryCodeDialog`.
- `features/recovery/web_encryption_gate.dart` (763 lines) mixes a screen, gate state, a
  `ConversationKeyStore` implementation and a **second copy** of `_RecoveryCodeDialog`
  (`boot.dart:776` and `web_encryption_gate.dart:743`).
- `core/storage/` (15 files, ~2.8k lines) mixes crypto, key lifecycle, conversation persistence
  and Riverpod DI in one flat folder.
- Presentation reaches into data: `core/ai/ai_providers.dart:7` constructs `RiverAiService`, and
  `core/theme/theme_notifier.dart` reads `SharedPreferences` directly.
- `core/storage/recovery_code_service.dart:159` knows chat storage **key names** and filters
  preferences keys by prefix to wipe conversation data.

The app will keep growing, so boundaries must be enforceable rather than aspirational.

## 2. Goals

1. Every feature has the same internal shape: `domain/`, `data/`, `presentation/` (layers that
   have content only — no empty folders).
2. The dependency rule `presentation -> domain <- data` holds, with `app/` as the only
   composition root allowed to know concrete adapters.
3. Boundaries are enforced by a test that fails CI, with a shrinking allow-list so the migration
   can land incrementally.
4. No behavior change: `flutter analyze` stays at 0 issues, the test suite stays green with an
   identical count, and the format gate stays clean.
5. `README.md`'s project-structure block matches the tree at the end.

## 3. Non-goals

- **No code moves outside `lib/` and `test/`.** Platform folders, `assets/`, `server/`, `tool/`,
  `store/`, `docs/` keep their current contents; the only docs added are this spec and the
  wave migration log.
- **`lib/l10n/` is untouched.** Moving generated output would require editing `l10n.yaml` and
  regenerating for no architectural gain.
- **No DTO layer** (see §8.1).
- **No use-case layer during the move waves** (see §8.2).
- **No state-management or package changes.** Riverpod stays; no codegen, no freezed, no
  go_router.
- No push, no release build, no signing changes.

## 4. Target structure

```
lib/
├── main.dart
├── app/                                  # composition root: may import everything
│   ├── app.dart
│   ├── bootstrap/
│   │   ├── bootstrap.dart                # Bootstrap, WebBootstrap, bootstrapApp()
│   │   └── bootstrap_result.dart         # BootstrapResult + overrides
│   ├── di/
│   │   ├── app_overrides.dart            # ports <- concrete adapters
│   │   └── app_providers.dart            # boot-owned cipher (composition root only)
│   ├── shell/
│   │   ├── boot_loader.dart              # BootLoader + _StartupErrorScreen
│   │   └── web_encryption_gate.dart      # pre-boot screen; may touch crypto adapters
│   └── listeners/
│       ├── persistence_failure_listener.dart
│       └── reminder_reconciler.dart
│
├── core/                                 # shared kernel: never imports features/
│   ├── domain/                           # pure Dart (foundation allowed), no Riverpod
│   │   └── ports/
│   │       ├── key_store.dart            # KeyStore + KeyReadResult
│   │       ├── api_key_preferences.dart   # tombstone + legacy cleanup
│   │       └── conversation_key_verifier.dart  # "does this key open saved chats?"
│   ├── data/                             # adapters only
│   │   ├── crypto/
│   │   │   ├── conversation_cipher.dart
│   │   │   ├── secret_wrap.dart
│   │   │   └── conversation_key_lock{,_contract,_io,_stub}.dart
│   │   ├── keys/
│   │   │   ├── secure_key_store.dart
│   │   │   ├── memory_key_store.dart
│   │   │   ├── key_preferences.dart
│   │   │   ├── legacy_key_migration.dart
│   │   │   ├── web_key_store.dart
│   │   │   └── web_reset_key_store.dart
│   ├── presentation/                     # shared UI + all Riverpod port providers
│   │   ├── clipboard/clipboard_service.dart
│   │   ├── providers/
│   │   │   ├── key_store_providers.dart
│   │   │   └── storage_providers.dart    # sharedPreferencesProvider + encryption flag
│   │   └── theme/
│   │       ├── app_theme.dart
│   │       ├── app_colors.dart
│   │       └── theme_notifier.dart
│   ├── routing/                          # dependency-free leaves: routes + public links
│   │   ├── routes.dart
│   │   └── links.dart
│   ├── ai/                               # shared AI module (chat + settings + auth), layered
│   │   ├── domain/
│   │   │   ├── ai_model.dart
│   │   │   ├── ai_service.dart
│   │   │   ├── api_config.dart
│   │   │   └── base_url.dart
│   │   ├── data/
│   │   │   └── river/{river_ai_service,sse_pump,sse_protocol,http_error_mapper}.dart
│   │   └── presentation/providers/
│   │       ├── ai_providers.dart
│   │       ├── effective_model_provider.dart
│   │       ├── max_tokens_provider.dart
│   │       └── system_prompt_provider.dart
│   └── utils/                            # pure helpers only (no widgets, no state, no I/O)
│       ├── app_assets.dart
│       └── debug_log.dart
│
└── features/                             # vertical slices: never import each other
    ├── chat/
    │   ├── domain/
    │   │   ├── entities/{message,conversation,chat_state}.dart
    │   │   ├── ports/conversation_store.dart
    │   │   └── services/{conversation_service,conversation_writer,chat_history_window}.dart
    │   ├── data/
    │   │   ├── datasources/{prefs_conversation_store,memory_conversation_store}.dart
    │   │   └── mappers/conversation_hydration.dart
    │   └── presentation/
    │       ├── providers/
    │       ├── screens/{home_screen,conversations_screen}.dart
    │       └── widgets/
    ├── auth/                              # presentation-only: one onboarding flag
    │   └── presentation/{providers,screens}
    ├── settings/                          # presentation-only: locale + AI settings UI
    │   └── presentation/{providers,screens,widgets}
    ├── notifications/
    │   ├── domain/
    │   │   ├── entities/reminder_settings.dart
    │   │   ├── ports/{notification_platform,reminder_store}.dart
    │   │   └── services/notification_service.dart
    │   ├── data/{platform_notifications,prefs_reminder_store}.dart
    │   └── presentation/{providers,widgets}
    └── recovery/
        ├── domain/ports/recovery_service.dart
        ├── data/recovery_code_service.dart
        └── presentation/
            ├── screens/recovery_code_gate.dart
            └── widgets/{recovery_code_tile,recovery_code_dialog}.dart
```

### 4.1 Where cross-feature things live

| Thing | Home | Why |
|---|---|---|
| AI contract, River config, AI settings state | `core/ai/**` | imported by chat, settings and auth today; features may not import each other |
| Encryption, key storage, preferences adapters | `core/data/**` + `core/domain/ports` | used by chat persistence, recovery and AI settings |
| Theme, colors, clipboard | `core/presentation/**` | shared UI concerns |
| `Message`, `Conversation`, conversation persistence | `features/chat/**` | only chat owns them; `core` must not learn chat concepts |
| "Can this key open the saved chats?" capability | `core/domain/ports/conversation_key_verifier.dart`, implemented in chat data, wired in `app/di` | recovery and the web gate need the answer, not chat's key names |

## 5. Dependency rules (enforced)

| Rule | Statement |
|---|---|
| **R1** | `core/**` must not import `features/**` |
| **R2** | `features/<a>/**` must not import `features/<b>/**` |
| **R3** | `features/*/domain/**` and `core/domain/**` may import only `dart:*`, their own `domain/`, `core/domain`, `core/ai/domain`, `core/utils/`, and `flutter/foundation` (it re-exports pure types and `kIsWeb`, which `ai_model`/`notification_service` already rely on). Forbidden: `flutter/material`, `flutter/widgets`, `flutter/services`, `flutter_riverpod`, `http`, `shared_preferences`, `flutter_secure_storage`, `pointycastle`. |
| **R4** | `features/*/data/**` and `core/data/**` may import their own module's `domain/`, `core/domain`, `core/ai/domain`, `core/data`, `core/utils/`, `dart:*`, and third-party packages. Forbidden: `presentation/`, `flutter_riverpod`, `flutter/material`, `flutter/widgets`. |
| **R5** | `features/*/presentation/**` and `core/presentation/**` may import their own `presentation/`, their own feature's `domain/`, `core/domain`, `core/presentation`, `core/ai/domain`, `core/ai/presentation`, and `core/utils/`. Forbidden: any `data/` directory, including `core/ai/data`. |
| **R6** | Only `app/**` may import `features/*/data/**`, `core/data/**` and `core/ai/data/**`, and is the only place that constructs concrete adapters. |
| **R7** | Riverpod provider declarations live in `presentation/` (or `app/di/`). `data/` never imports `flutter_riverpod`. Ports used by presentation are declared as providers that throw `'<name> must be overridden in ProviderScope'` unless a safe default exists. |
| **R8** | A library may not `export` a `data/` path from a `presentation/` file (kills `ai_providers.dart:14`). |
| **R9** | `features/**` must not import `app/**`. The composition root may depend on the features; the reverse inverts the dependency direction (it was how recovery presentation read the boot cipher before `conversationsEncryptedProvider`). |

`core/utils/` holds pure, dependency-free helpers only (`app_assets.dart`,
`debug_log.dart`); all three layers may import it, and it never reaches back.

`core/ai` is the only module inside `core/` with its own three layers; it is a shared module,
not a feature. Features may import `core/ai/domain` and `core/ai/presentation` under R4/R5; only
`app/` imports `core/ai/data`.

## 6. File mapping

Paths are `lib/`-relative. Files not listed keep their path.

### 6.1 `app/`

| Now | After |
|---|---|
| `app/app.dart` | unchanged |
| `app/links.dart`, `app/routes.dart` | `core/routing/links.dart`, `core/routing/routes.dart` (W5 put them under `app/routing/`; the review fix wave moved them out of `app/` so features can import route constants without breaking R9) |
| `app/boot.dart` lines 27-395 | `app/bootstrap/bootstrap.dart` + `app/bootstrap/bootstrap_result.dart` |
| `app/boot.dart` lines 396-775 | `app/shell/boot_loader.dart` |
| `features/recovery/web_encryption_gate.dart` | `app/shell/web_encryption_gate.dart` (pre-boot screen) + `core/data/keys/web_reset_key_store.dart` |
| `app/boot.dart` `_RecoveryCodeDialog` (776) | deleted; use `features/recovery/presentation/widgets/recovery_code_dialog.dart` |
| `app/persistence_failure_listener.dart` | `app/listeners/persistence_failure_listener.dart` |
| `app/reminder_reconciler.dart` | `app/listeners/reminder_reconciler.dart` |

### 6.2 `core/`

| Now | After |
|---|---|
| `core/ai/ai_model.dart` | `core/ai/domain/ai_model.dart` |
| `core/ai/ai_service.dart` | `core/ai/domain/ai_service.dart` |
| `core/ai/base_url.dart` | `core/ai/domain/base_url.dart` |
| `core/ai/api_config.dart` | `core/ai/domain/api_config.dart` |
| `core/ai/river_ai_service.dart` | `core/ai/data/river/river_ai_service.dart` |
| `core/ai/sse_pump.dart`, `sse_protocol.dart`, `http_error_mapper.dart` | `core/ai/data/river/` |
| `core/ai/ai_providers.dart` (drop the `export base_url.dart`) | `core/ai/presentation/providers/ai_providers.dart` |
| `core/ai/{effective_model,max_tokens,system_prompt}_provider.dart` | `core/ai/presentation/providers/` |
| `core/chat/message.dart` | `features/chat/domain/entities/message.dart` |
| `core/services/clipboard_service.dart` | `core/presentation/clipboard/clipboard_service.dart` |
| `core/theme/app_theme.dart` | `core/presentation/theme/app_theme.dart` |
| `core/theme/theme_notifier.dart` | `core/presentation/theme/theme_notifier.dart` |
| `core/utils/app_colors.dart` | `core/presentation/theme/app_colors.dart` |
| `core/utils/{app_assets,debug_log}.dart` | unchanged |
| `core/storage/conversation.dart` | `features/chat/domain/entities/conversation.dart` |
| `core/storage/conversation_store.dart` interface | `features/chat/domain/ports/conversation_store.dart` |
| `core/storage/conversation_store.dart` impl + key constants | `features/chat/data/datasources/prefs_conversation_store.dart` |
| `core/storage/conversation_hydration.dart` | `features/chat/data/mappers/conversation_hydration.dart` |
| `core/storage/memory_conversation_store.dart` | `features/chat/data/datasources/memory_conversation_store.dart` |
| `core/storage/conversation_cipher.dart`, `secret_wrap.dart` | `core/data/crypto/` |
| `core/storage/conversation_key_lock{,_contract,_io,_stub}.dart` | `core/data/crypto/` (keep the conditional-import trio together) |
| `core/storage/key_store.dart` `KeyStore`, `KeyReadResult` | `core/domain/ports/key_store.dart` |
| `core/storage/key_store.dart` `SecureKeyStore`, `MemoryKeyStore` | `core/data/keys/secure_key_store.dart`, `core/data/keys/memory_key_store.dart` |
| `core/storage/key_store.dart` `KeyPreferences`, `LegacyKeyMigration` | `core/data/keys/key_preferences.dart`, `core/data/keys/legacy_key_migration.dart` |
| `core/storage/web_key_store.dart` | `core/data/keys/web_key_store.dart` |
| `core/storage/recovery_code_service.dart` | `features/recovery/data/recovery_code_service.dart` |
| `core/storage/storage_providers.dart` | split across `core/presentation/providers/storage_providers.dart`, `core/presentation/providers/key_store_providers.dart`, `features/chat/presentation/providers/conversation_providers.dart` |

### 6.3 `features/`

| Now | After |
|---|---|
| `features/chat/providers/*` (except below) | `features/chat/presentation/providers/*` |
| `features/chat/providers/conversation_repository.dart` | `features/chat/domain/services/conversation_service.dart` (class `ConversationRepository` -> `ConversationService`) |
| `features/chat/providers/conversation_writer.dart` | `features/chat/domain/services/conversation_writer.dart` (it depends only on the store port, so it is domain-pure) |
| `features/chat/providers/chat_state.dart` | `features/chat/domain/entities/chat_state.dart` |
| `features/chat/providers/chat_history_window.dart` | `features/chat/domain/services/chat_history_window.dart` |
| `features/chat/screens/*` | `features/chat/presentation/screens/*` |
| `features/chat/widgets/*` | `features/chat/presentation/widgets/*` |
| `features/auth/onboarding_provider.dart` | `features/auth/presentation/providers/onboarding_provider.dart` |
| `features/auth/screens/onboarding_screen.dart` | `features/auth/presentation/screens/onboarding_screen.dart` |
| `features/settings/locale_provider.dart` | `features/settings/presentation/providers/locale_provider.dart` |
| `features/settings/screens/*`, `features/settings/widgets/*` | `features/settings/presentation/{screens,widgets}/*` |
| `features/notifications/notification_service.dart` | `features/notifications/domain/services/notification_service.dart` |
| `features/notifications/platform_notifications.dart` `NotificationPlatform` | `features/notifications/domain/ports/notification_platform.dart` |
| `features/notifications/platform_notifications.dart` `FlutterLocalNotificationsPlatform` | `features/notifications/data/platform_notifications.dart` |
| `features/notifications/reminder_store.dart` `ReminderSnapshot`/`ReminderStore` | `features/notifications/domain/entities/reminder_settings.dart`, `.../domain/ports/reminder_store.dart` |
| `features/notifications/reminder_store.dart` `PrefsReminderStore` | `features/notifications/data/prefs_reminder_store.dart` |
| `features/notifications/reminder_settings_provider.dart` | `features/notifications/presentation/providers/` |
| `features/notifications/reminder_settings_tile.dart` | `features/notifications/presentation/widgets/` |
| `features/recovery/recovery_code_gate.dart`, `recovery_code_tile.dart` | `features/recovery/presentation/{screens,widgets}/` |
| both `_RecoveryCodeDialog` copies | one `features/recovery/presentation/widgets/recovery_code_dialog.dart` |

### 6.4 New files (interfaces and wiring, no behavior)

| File | Purpose |
|---|---|
| `core/domain/ports/conversation_key_verifier.dart` | `bool opensWithKey(Uint8List key)`; replaces the key-prefix scan in recovery and the inline cipher in the web gate |
| `core/domain/ports/api_key_preferences.dart` | removal tombstone + legacy-key cleanup, so `ApiKeyNotifier` stops importing the data class |
| `features/recovery/domain/ports/recovery_service.dart` | the members presentation uses: `isConfigured`, `isSkipped`, `wrapped`, `generateCode`, `configure`, `skip` |
| `features/notifications/domain/ports/notification_platform.dart` | port split out of the platform file |
| `features/recovery/presentation/widgets/recovery_code_dialog.dart` | the single dialog |
| `app/di/app_overrides.dart` | one place that overrides stateless ports with adapters |
| `test/architecture/layer_boundaries_test.dart` | the enforcement test |
| `test/architecture/legacy_allowlist.dart` | shrinking exemption list, deleted in W6 |

## 7. Enforcement

`test/architecture/layer_boundaries_test.dart` walks every `.dart` file under `lib/`, extracts
`package:chat_ai_app/...` and relative imports, and asserts R1-R9.

- Violations are reported as `file -> import` (with the rule in brackets) so the failure is
  actionable. The pair is also the identity the allow-list used, so keying on the two paths
  kept a row exact; a line number would churn on every edit above the import.
- During the migration, `legacy_allowlist.dart` maps `file -> set of currently-allowed violating
  imports`. A new violation fails immediately; a stale entry (violation fixed but row kept) also
  fails, so the list cannot rot.
- W6 deletes the allow-list and the test becomes absolute.
- No new dependency: the test uses `dart:io` and string parsing only.

## 8. Exceptions (deliberate)

### 8.1 No DTO layer

Entities keep their `toJson`/`fromJson`. Clean Architecture purists would add DTOs and mappers;
at 12.5k lines that adds ~15 classes and zero behavior change. Split when the wire shape and the
storage shape actually diverge. Recorded so a future reader does not "fix" it.

### 8.2 No use-case layer in the move waves

Extracting `send_message`, `edit_message`, `stop_generation` out of `chat_provider` changes
control flow. That is a separate campaign after W6, with its own tests. The move waves are
behavior-neutral by contract.

### 8.3 `core/utils/` survives

Only `app_assets.dart` and `debug_log.dart` remain, with a written rule: pure, dependency-free
helpers. `app_colors.dart` leaves for `core/presentation/theme/` because it is a design token
file, not a utility.

## 9. Migration waves

Every wave is independently shippable and ends with the full gate set:

```
dart format lib test
flutter analyze --no-pub          # must be 0 issues
flutter test --no-pub             # must be green, count == baseline
```

| Wave | Content | Exit criteria | Risk |
|---|---|---|---|
| **W0** | Baseline capture; boundary test + allow-list seeded with every current violation; `docs/architecture/migration-log.md` started | Test suite green, allow-list matches reality, analyze 0 | Low |
| **W1** | Core paths: theme + colors -> `core/presentation/theme`; crypto/key files -> `core/data/{crypto,keys}`; clipboard -> `core/presentation/clipboard`; `core/utils` trimmed | Analyze 0, test count unchanged; every allow-list row is exact and annotated with the wave that clears it, and none is stale | Low |
| **W2** | `core/ai` layered; preferences provider moved out of the storage folder; `aiServiceFactoryProvider` removes the direct `RiverAiService` construction; drop the `export base_url` hack | AI tests green (`ai_providers_test`, `river/*`), allow-list rows for `core/ai/*` removed | Medium |
| **W3** | Chat slice: entities -> `chat/domain`, store split into port + datasource, `ConversationService`, providers/screens/widgets -> `presentation` | Chat tests green (provider, persistence, streaming, regressions), allow-list rows for chat removed | High |
| **W4** | Notifications + recovery slices; dialog dedupe; `ConversationKeyVerifier` replaces the key-prefix scan and the gate's inline cipher | Reminder + recovery tests green, only one `_RecoveryCodeDialog` exists (`rg` proof) | Med-High |
| **W5** | Auth + settings slices; `boot.dart` split into bootstrap/shell/di; listeners moved | Boot tests green (`boot`, `boot_web_mode`, `boot_recovery`, `encryption_boot`), allow-list empty for `lib/` | Medium |
| **W6** | Test tree mirrored; allow-list deleted; README + CONTRIBUTING updated; migration log closed | Boundary test passes with no allow-list, README tree == `git ls-files lib`, all gates green | Low |

Commit shape: one commit per wave, no push. Suggested subjects:

```
test(arch): enforce layer boundaries with a shrinking allow-list   # W0
refactor(core): move theme, crypto and key adapters into layers      # W1
refactor(ai): split the shared AI module into domain/data/presentation  # W2
refactor(chat): move the chat feature behind domain/data/presentation   # W3
refactor(recovery,notifications): split features and dedupe the recovery dialog  # W4
refactor(app): split bootstrap from the app shell and wire DI at the root        # W5
docs(arch): mirror the test tree, drop the allow-list, sync the README           # W6
```

## 10. Test mapping

| Now | After |
|---|---|
| `test/onboarding_screen_test.dart` | `test/features/auth/onboarding_screen_test.dart` |
| `test/home_screen_test.dart` | `test/features/chat/home_screen_flow_test.dart` (renamed: `test/features/chat/home_screen_test.dart` already exists and covers a different flow) |
| `test/model/message_test.dart` | `test/features/chat/domain/message_test.dart` |
| `test/core/chat/message_json_test.dart` | `test/features/chat/domain/message_json_test.dart` |
| `test/theme/*` | `test/core/presentation/theme/*` |
| `test/core/utils/app_colors_test.dart` | `test/core/presentation/theme/app_colors_test.dart` |
| `test/core/storage/{conversation_store,encrypted_conversation_store,conversation_encryption_data_safety,conversation_encryption_migration,memory_conversation_store,conversation_writer}_test.dart` | `test/features/chat/data/...` |
| `test/core/storage/{conversation_cipher,secret_wrap}_test.dart` | `test/core/data/crypto/...` |
| `test/core/storage/{conversation_key_store,key_store_migration,web_key_store}_test.dart` | `test/core/data/keys/...` |
| `test/core/storage/storage_providers_test.dart` | `test/features/chat/presentation/providers/...` (the migration status notifier moves with chat) |
| `test/core/ai/river/*` | `test/core/ai/data/river/*` |
| `test/features/settings/system_prompt_provider_test.dart` | `test/core/ai/presentation/providers/` (it tests a `core/ai` file) |
| everything else | same relative path, layers inserted where the file moved |

`test/helpers/` and `test/web/csp_test.dart` stay.

## 11. Risks and mitigations

| Risk | Mitigation |
|---|---|
| Import rewrites break the build in a way `analyze` catches only partially | `flutter analyze` is the oracle after every move batch; rewrites are mechanical (`package:chat_ai_app/<old>` -> `<new>`), applied by a throwaway script outside the repo |
| A forgotten port override throws at runtime | Every port provider's default throws with the existing `'must be overridden in ProviderScope'` message; `app_overrides.dart` is the single wiring point; boot tests cover the override set |
| Test count drifts because a test file is dropped during a move | W0 records the exact count in the migration log; every wave re-checks and reports the delta. A drop is a stop condition |
| Two test files with the same basename collide in a mirrored folder | Known case: `home_screen_test.dart`; renamed in §10. W6 pre-checks for collisions before moving |
| Riverpod state notifiers are hard to move without behavior change | Notifiers move as whole files; their `build()` bodies are untouched in move waves |
| `dart format` churn from path-only moves | Format gate runs after each wave; moves do not reflow code |
| `core/ai/presentation` becomes a new dumping ground | R5/R7 apply to it like any presentation folder; it may only hold provider state for the AI module |

## 12. Success criteria

1. `flutter analyze --no-pub` -> 0 issues.
2. `flutter test --no-pub` -> green with **949 executed tests**: the 942 W0 baseline plus **7
   authorized guard tests** (4 landed during W1-W6, 3 in the review fix wave). The count guard
   means "no test lost", not "count frozen": every added test is a named guard and no existing
   test was skipped, deleted or weakened.
3. `dart format --output=none --set-exit-if-changed lib test` -> clean.
4. `test/architecture/layer_boundaries_test.dart` passes with **no allow-list file**, and its
   live test asserts a non-empty graph before checking rules.
5. `rg -l "class _RecoveryCodeDialog" lib` lists exactly one file.
6. `rg "conversationKeyPrefix|ConversationStore" lib/features/recovery` returns nothing.
7. README project-structure block matches `git ls-files lib`.
8. No commit pushed. The campaign keeps a small, gated commit shape: one commit per wave
   (W0-W6), separate docs/plan ratifications, and one review fix wave — not a single
   monolithic commit. Every `lib/` or `test/` change landed behind the gate set above.

## 13. Decision log

| Decision | Rationale |
|---|---|
| Feature-sliced layers, not global `lib/domain` | keeps locality; the repo is already feature-first and features have zero cross-imports |
| Not package-per-layer | melos + 4 pubspecs + slower CI is a tax with no payer at 12.5k lines |
| Boundary test instead of a custom lint | no new dependency, runs in the existing `flutter test` gate |
| Shrinking allow-list instead of a big-bang move | each wave is shippable and reviewable |
| Riverpod providers in `presentation/` | removes `flutter_riverpod` from `data/` and makes the override rule enforceable |
| No `AppFailure` or `Clock` abstractions | nothing today needs them; adding them would be speculative |
| `lib/l10n` untouched | toolchain path, not architecture |

## 14. Revision 2 (during planning)

Four corrections after reading the code. All of them narrow the work; none changes the target
shape, the dependency rules, or the wave order.

1. **`local_data_reset` -> `conversation_key_verifier`.** The key-prefix scan in
   `recovery_code_service.dart:159` *verifies a candidate key*; it deletes nothing. The web gate
   performs the same check inline (`web_encryption_gate.dart:267`). One port serves both.
2. **`web_encryption_gate.dart` moves to `app/shell/`**, not `recovery/presentation/`. It is the
   pre-boot screen and it constructs the cipher and the web key store; `app/` is the layer allowed
   to do that. `_WebResetKeyStore` moves to `core/data/keys/web_reset_key_store.dart`.
3. **Dropped `ThemePreferences`, `LocalePreferences` and `AiSettingsStore`.** The rules already
   allow presentation to use `shared_preferences` as a package; the violation was that the
   provider *file* lived in `core/storage/`. Moving the declaration to
   `core/presentation/providers/` fixes it with zero test churn. A `PreferencesStore` wrapper
   would touch 24 test files to hide one package import.
4. **Added `ApiKeyPreferences` and `RecoveryService` ports**, and port providers now throw until
   `BootstrapResult.overrides` or `app_overrides.dart` installs the adapter. Riverpod provider
   declarations stay in presentation.

Consequence: `auth` and `settings` are presentation-only. A one-boolean onboarding flag and a
locale string do not earn a domain/data pair; the rules apply to layers that exist.

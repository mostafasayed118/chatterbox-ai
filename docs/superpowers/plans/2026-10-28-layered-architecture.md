# Layered Architecture Restructure — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Move `lib/` and `test/` into a feature-sliced layered structure, with boundary rules enforced by a test that fails CI, without changing behavior.

**Architecture:** Each feature gets `domain/` (pure entities + ports), `data/` (adapters), and `presentation/` (Riverpod state + widgets). `core/` is the shared kernel with the same three layers plus the shared `ai` module. `app/` is the only composition root allowed to import `data/` and construct adapters. A Dart test parses imports and enforces the rules; a shrinking allow-list lets the migration land in seven gated waves.

**Tech Stack:** Flutter 3.47.5, Dart 3.13.4, Riverpod 2.6.1, `flutter_test`, `dart:io` for the boundary test. No new dependencies.

**Spec:** `docs/architecture/2026-10-28-layered-architecture-design.md` (read §5 rules, §6 mapping, §9 waves, §14 Revision 2 before starting).

## Global Constraints

- **Behavior-neutral:** no logic, string, key-name, or widget-tree change. Only paths, imports, and the ports listed in this plan.
- **Gates after every task:** `flutter analyze --no-pub` = 0 issues; `flutter test --no-pub` green with count equal to the W0 baseline; `dart format --output=none --set-exit-if-changed lib test` clean.
- **One commit per task**, no push. Commit subjects are given per task.
- **No new dependencies.** No codegen, no melos, no custom lint.
- **`lib/l10n/` is untouched.** `android/ ios/ web/ windows/ macos/ linux/ assets/ server/ tool/ store/` are untouched.
- **Port providers throw until overridden.** Message format: `'<name> must be overridden in ProviderScope'`.
- **Spec Revision 2 applies** (§14): `conversation_key_verifier` instead of `local_data_reset`; web gate lives in `app/shell/`; no `ThemePreferences`/`LocalePreferences`/`AiSettingsStore`; auth and settings are presentation-only.
- Windows shell is PowerShell. Use `git mv` (not copy+delete) so history follows the file.

## Review Focus

These are the failure modes no existing test catches on its own. Each has a pinning test in the task that owns the code.

1. **A renamed SharedPreferences key silently orphans saved data.** Users lose chat history but every test still passes. Pinned by the key-literal guard in Task 9 and Task 12.
2. **A port provider nothing overrides throws only on a screen with no widget test.** Pinned by the provider-resolution test in Task 15.
3. **The web passphrase gate is the only pre-boot path that constructs crypto directly.** Pinned by keeping and re-running `web_encryption_gate_test` in Task 13.
4. **Two `_RecoveryCodeDialog` classes: deleting the wrong one compiles.** Pinned by a source-count test in Task 13.
5. **A test file moved into a folder where a same-named file exists overwrites it, lowering the count.** Pinned by the collision pre-check and count check in Task 17.

---

## Task 1: Boundary test harness with a shrinking allow-list (W0)

**Files:**
- Create: `test/architecture/import_graph.dart`
- Create: `test/architecture/layer_boundaries_test.dart`
- Create: `test/architecture/legacy_allowlist.dart`

**Interfaces:**
- Produces: `Map<String, Set<String>> buildImportGraph({String root = 'lib'})` — keys and values are `lib/`-relative POSIX paths.
- Produces: `List<Violation> findViolations(Map<String, Set<String>> graph, Map<String, Set<String>> allowList)` with `Violation(String importer, String imported, String rule)`.
- Produces: `const Map<String, Set<String>> kLegacyViolations`.

- [ ] **Step 1: Write the failing rule test**

Create `test/architecture/layer_boundaries_test.dart` with a pure unit test that needs the rule engine:

```dart
import 'import_graph.dart';

void main() {
  test('R5 flags presentation importing data', () {
    final graph = <String, Set<String>>{
      'features/chat/presentation/providers/chat_provider.dart': <String>{
        'features/chat/data/datasources/prefs_conversation_store.dart',
      },
    };
    final violations = findViolations(graph, const <String, Set<String>>{});
    expect(violations.single.rule, 'R5');
  });
}
```

- [ ] **Step 2: Run it to verify it fails**

Run: `flutter test test/architecture/layer_boundaries_test.dart`
Expected: compile error — `findViolations` is not defined.

- [ ] **Step 3: Implement the graph parser and rules**

`import_graph.dart` must:

- Walk every `.dart` under `lib/` (`Directory('lib').listSync(recursive: true)`).
- Match import/export lines with `RegExp(r'''^\s*(?:import|export)\s+['"]([^'"]+)['"]''')`.
- Resolve `package:chat_ai_app/<x>` to `lib/<x>`; resolve relative paths against the importing file and normalize `..`.
- Skip `dart:` and third-party packages from the graph but keep them available for package bans.

Layer of a path is the first segment in `{domain, data, presentation}` found in the path; otherwise `none`. Module of a path is `core` or `features/<name>`.

Rules to implement, exactly as specified in the spec §5 (Revision 2 does not change them):

- **R1:** importer under `core/` importing `features/`.
- **R2:** importer under `features/<a>/` importing `features/<b>/`.
- **R3:** importer layer `domain` importing any of `flutter/material.dart`, `flutter/widgets.dart`, `flutter/services.dart`, `flutter_riverpod`, `http/`, `shared_preferences/`, `flutter_secure_storage/`, `pointycastle/`; or importing a path outside its own module's `domain/`, `core/domain`, `core/ai/domain`, `core/utils/` (pure helpers only); or importing a path whose layer is `data` or `presentation`.
- **R4:** importer layer `data` importing a path whose layer is `presentation`; or importing `flutter_riverpod`, `flutter/material.dart`, `flutter/widgets.dart`.
- **R5:** importer layer `presentation` importing any path whose layer is `data`.
- **R6:** importer not under `app/` and not layer `data` importing a path whose layer is `data`.
- **R7:** importer layer `data` importing `flutter_riverpod` (same check as R4, reported as R7 when the import is the package rather than a file).
- **R8:** a `presentation` file with an `export` whose target layer is `data`.

`findViolations` removes entries present in the allow-list, and also reports a `Violation(importer, imported, 'STALE')` for an allow-list entry that is no longer a real violation.

- [ ] **Step 4: Add the live test and seed the allow-list**

Append a test that runs the graph against the real tree:

```dart
test('lib respects the layer rules', () {
  final violations = findViolations(
    buildImportGraph(),
    kLegacyViolations,
  );
  expect(violations, isEmpty, reason: violations.join('\n'));
});
```

`legacy_allowlist.dart` starts as `const <String, Set<String>>{}`. Run the test: at W0 it must pass, because R5/R6 only fire on paths that already contain `domain/`, `data/`, or `presentation/` segments and none exist yet.

- [ ] **Step 5: Prove the test catches a violation**

Add `import 'package:chat_ai_app/features/chat/widgets/composer.dart';` to `lib/core/utils/debug_log.dart` (temporarily), run `flutter test test/architecture/layer_boundaries_test.dart`, and confirm it fails with `R1`. Remove the import, run again, confirm pass.

- [ ] **Step 6: Commit**

```bash
git add test/architecture
git commit -m "test(arch): enforce layer boundaries with a shrinking allow-list"
```

---

## Task 2: Baseline capture and migration log (W0)

**Files:**
- Create: `docs/architecture/migration-log.md`

**Interfaces:**
- Produces: the baseline test count every later task compares against.

- [ ] **Step 1: Record the format baseline**

Run: `dart format --output=none --set-exit-if-changed lib test`
Expected: exit 0. If it fails, run `dart format lib test` first and commit that separately as `style: format the tree before the restructure`.

- [ ] **Step 2: Record analyze**

Run: `flutter analyze --no-pub`
Expected: `No issues found!`. If any issues exist, stop and report — the campaign starts from green.

- [ ] **Step 3: Record the test count**

Run: `flutter test --no-pub --reporter expanded`
Expected: all tests pass. Copy the exact `+N` count from the final line.

- [ ] **Step 4: Write the log**

Create `docs/architecture/migration-log.md`:

```markdown
# Layered restructure — migration log

Baseline (2026-10-28, HEAD after Task 1):

| Gate | Result |
|---|---|
| `flutter analyze --no-pub` | 0 issues |
| `flutter test --no-pub` | <N> passed |
| `dart format --output=none --set-exit-if-changed lib test` | clean |

| Wave | Commit | Analyze | Tests | Allow-list rows | Notes |
|---|---|---|---|---|---|
| W0 | (this commit) | 0 | <N> | 0 | harness + baseline |
```

- [ ] **Step 5: Commit**

```bash
git add docs/architecture/migration-log.md
git commit -m "docs(arch): record the pre-restructure gate baseline"
```

---

## Task 3: Move theme and design tokens (W1)

**Files:**
- Move: `lib/core/theme/app_theme.dart` -> `lib/core/presentation/theme/app_theme.dart`
- Move: `lib/core/theme/theme_notifier.dart` -> `lib/core/presentation/theme/theme_notifier.dart`
- Move: `lib/core/utils/app_colors.dart` -> `lib/core/presentation/theme/app_colors.dart`
- Test: `test/theme/*` stays in place until Task 17.

**Interfaces:**
- Consumes: nothing from earlier tasks.
- Produces: `package:chat_ai_app/core/presentation/theme/{app_theme,theme_notifier,app_colors}.dart` with unchanged public symbols (`lightModeTheme`, `darkModeTheme`, `ChatPalette`, `FontSize`, `themeProvider`, `ThemeNotifier`, `AppColors`, `kThemeModes`).

- [ ] **Step 1: Move the files**

```bash
git mv lib/core/theme/app_theme.dart lib/core/presentation/theme/app_theme.dart
git mv lib/core/theme/theme_notifier.dart lib/core/presentation/theme/theme_notifier.dart
git mv lib/core/utils/app_colors.dart lib/core/presentation/theme/app_colors.dart
```

- [ ] **Step 2: Rewrite imports**

Replace in `lib/` and `test/`:

- `package:chat_ai_app/core/theme/` -> `package:chat_ai_app/core/presentation/theme/`
- `package:chat_ai_app/core/utils/app_colors.dart` -> `package:chat_ai_app/core/presentation/theme/app_colors.dart`

Verify: `rg "core/theme/|core/utils/app_colors.dart" lib test` returns no matches.

- [ ] **Step 3: Run the gates**

Run: `flutter analyze --no-pub`, then `flutter test --no-pub test/theme test/core/utils/app_colors_test.dart`, then the full suite. Expected: 0 issues, all pass, count unchanged.

- [ ] **Step 4: Check the boundary test**

Run: `flutter test test/architecture/layer_boundaries_test.dart`
Expected: pass. `theme_notifier.dart` now imports `storage_providers.dart` from `core/storage/`, but that file has no `data/` segment yet, so R5 does not fire. If it does fire, add the exact pair to `kLegacyViolations` — it disappears in Task 6.

- [ ] **Step 5: Commit**

```bash
git add -A lib test
git commit -m "refactor(core): move theme and design tokens under core/presentation"
```

---

## Task 4: Move crypto and key-lock files (W1)

**Files:**
- Move: `lib/core/storage/conversation_cipher.dart` -> `lib/core/data/crypto/conversation_cipher.dart`
- Move: `lib/core/storage/secret_wrap.dart` -> `lib/core/data/crypto/secret_wrap.dart`
- Move: `lib/core/storage/conversation_key_lock.dart`, `conversation_key_lock_contract.dart`, `conversation_key_lock_io.dart`, `conversation_key_lock_stub.dart` -> `lib/core/data/crypto/`

**Interfaces:**
- Produces: unchanged `ConversationCipher`, `ConversationKey`, `ConversationKeyException`, `KeyWrap`, `ConversationKeyLock` symbols at `core/data/crypto/`.

- [ ] **Step 1: Move and rewrite**

```bash
git mv lib/core/storage/conversation_cipher.dart lib/core/data/crypto/conversation_cipher.dart
git mv lib/core/storage/secret_wrap.dart lib/core/data/crypto/secret_wrap.dart
git mv lib/core/storage/conversation_key_lock.dart lib/core/data/crypto/conversation_key_lock.dart
git mv lib/core/storage/conversation_key_lock_contract.dart lib/core/data/crypto/conversation_key_lock_contract.dart
git mv lib/core/storage/conversation_key_lock_io.dart lib/core/data/crypto/conversation_key_lock_io.dart
git mv lib/core/storage/conversation_key_lock_stub.dart lib/core/data/crypto/conversation_key_lock_stub.dart
```

Replace `package:chat_ai_app/core/storage/conversation_cipher.dart` -> `package:chat_ai_app/core/data/crypto/conversation_cipher.dart`, and the same for `secret_wrap`, `conversation_key_lock*`. The conditional import inside `conversation_key_lock.dart` is relative (`_io.dart`, `_stub.dart`) and needs no change.

Verify: `rg "core/storage/conversation_cipher|core/storage/secret_wrap|core/storage/conversation_key_lock" lib test` returns nothing.

- [ ] **Step 2: Run the gates**

Targeted: `flutter test test/core/storage/conversation_cipher_test.dart test/core/storage/secret_wrap_test.dart test/core/storage/conversation_key_store_test.dart`. Then analyze, full suite, boundary test. Expected: 0 issues, count unchanged.

Moving `core/data/crypto/` before its consumers have layers makes R6 fire from `core/storage/*` and `features/recovery/web_encryption_gate.dart`. Add those exact pairs to `kLegacyViolations`, each annotated with the task that clears it, and re-run. A row that is not currently a real violation fails as `STALE`.

- [ ] **Step 3: Commit**

```bash
git add -A lib test
git commit -m "refactor(core): move crypto adapters under core/data"
```

---

## Task 5: Split `key_store.dart` into a port and adapters (W1)

**Files:**
- Create: `lib/core/domain/ports/key_store.dart` (`KeyStore`, `KeyReadResult`)
- Create: `lib/core/domain/ports/api_key_preferences.dart`
- Create: `lib/core/data/keys/secure_key_store.dart`
- Create: `lib/core/data/keys/memory_key_store.dart`
- Create: `lib/core/data/keys/key_preferences.dart`
- Create: `lib/core/data/keys/legacy_key_migration.dart`
- Move: `lib/core/storage/web_key_store.dart` -> `lib/core/data/keys/web_key_store.dart`
- Delete: `lib/core/storage/key_store.dart` after the split
- Test: `test/core/storage/key_store_migration_test.dart` stays; import paths updated in Step 4.

**Interfaces:**
- Produces: `abstract class KeyStore { bool get isSessionOnly; Future<String?> read(); Future<KeyReadResult> readWithStatus(); Future<bool> write(String value); Future<bool> delete(); }`
- Produces: `class KeyReadResult { const KeyReadResult.missing(); const KeyReadResult.present(String value); const KeyReadResult.failed(); bool get failed; String? get value; }` (preserve the existing members exactly).
- Produces: `abstract interface class ApiKeyPreferences { Future<bool> clearRemovalTombstone(); Future<bool> writeRemovalTombstone(); Future<bool> removeLegacyKey(); }`
- Produces: `class KeyPreferences implements ApiKeyPreferences` with the existing members `legacyKey`, `removalTombstone` plus the three interface methods.
- Produces: `Future<LegacyKeyMigration> migrateLegacyKey(SharedPreferences preferences, KeyStore store)` in `legacy_key_migration.dart` (unchanged signature).
- Produces: `class LegacyKeyMigration { const LegacyKeyMigration({String? sessionKey, bool storageFailed = false}); }`.

- [ ] **Step 1: Split without editing bodies**

Cut the existing declarations by class; do not rewrite any method body:
- `KeyStore`, `KeyReadResult` -> `core/domain/ports/key_store.dart` (imports `package:flutter/foundation.dart` for `debugLog` usage inside the default `readWithStatus` — keep it).
- `SecureKeyStore` -> `core/data/keys/secure_key_store.dart`
- `MemoryKeyStore` -> `core/data/keys/memory_key_store.dart`
- `KeyPreferences` -> `core/data/keys/key_preferences.dart`, declared `class KeyPreferences implements ApiKeyPreferences`
- `LegacyKeyMigration`, `migrateLegacyKey` -> `core/data/keys/legacy_key_migration.dart`

- [ ] **Step 2: Move the providers out of the data file**

Create `lib/core/presentation/providers/key_store_providers.dart` with the two providers from the old file, unchanged except `keyPreferencesProvider` now returns the port type:

```dart
final keyPreferencesProvider = Provider<ApiKeyPreferences>(
  (ref) => KeyPreferences(ref.watch(sharedPreferencesProvider)),
);
final keyStoreProvider = Provider<KeyStore>((ref) => const SecureKeyStore());
```

Keep the existing bodies and comments; only the type and file change.

- [ ] **Step 3: Fix imports across `lib/` and `test/`**

- `package:chat_ai_app/core/storage/key_store.dart` -> the specific new file(s) each consumer needs.
- `package:chat_ai_app/core/storage/web_key_store.dart` -> `core/data/keys/web_key_store.dart`.

Verify: `rg "core/storage/key_store|core/storage/web_key_store" lib test` returns nothing.

- [ ] **Step 4: Run the gates**

Targeted: `flutter test test/core/storage/key_store_migration_test.dart test/core/storage/web_key_store_test.dart`. Then analyze, full suite, boundary test. Expected: 0 issues, count unchanged. `core/data/keys/*` must not import `flutter_riverpod`; if it does, the provider split in Step 2 was incomplete.

- [ ] **Step 5: Commit**

```bash
git add -A lib test
git commit -m "refactor(core): split the key store port from its adapters"
```

---

## Task 6: Move preference and port providers into presentation (W1)

**Files:**
- Move: `lib/core/storage/storage_providers.dart` -> `lib/core/presentation/providers/storage_providers.dart`
- Create: `lib/app/di/app_providers.dart` (`conversationCipherProvider`)
- Modify: `lib/core/presentation/providers/key_store_providers.dart` (make `keyPreferencesProvider` a throwing port provider)
- Modify: `lib/app/boot.dart` (`BootstrapResult.overrides` installs `KeyPreferences`)
- Modify: `lib/core/presentation/theme/theme_notifier.dart` (import path)
- Modify: the test containers that read `keyPreferencesProvider`
- Modify: `test/architecture/legacy_allowlist.dart` (delete the R5 row for `key_store_providers.dart`, fix the header wording)

**Interfaces:**
- Produces: `sharedPreferencesProvider`, `conversationStoreProvider`, `initialConversationMigrationFailedProvider`, `conversationMigrationFailedProvider` at `core/presentation/providers/storage_providers.dart` with unchanged types.
- Produces: `final conversationCipherProvider = Provider<ConversationCipher?>((ref) => null);` in `app/di/app_providers.dart`. It moves to `app/` because its type is a data class and presentation may not import `core/data`.

- [ ] **Step 1: Move and rewrite**

```bash
git mv lib/core/storage/storage_providers.dart lib/core/presentation/providers/storage_providers.dart
```

Replace `package:chat_ai_app/core/storage/storage_providers.dart` -> `package:chat_ai_app/core/presentation/providers/storage_providers.dart` in `lib/` and `test/`.

Its imports change from relative `conversation_store.dart` to the new absolute paths, and its `../data/crypto/conversation_cipher.dart` import becomes a package path. `conversationStoreProvider` still returns `ConversationStore` from `core/storage/conversation_store.dart` until Task 9.

- [ ] **Step 2: Move the cipher provider to the composition root**

Cut `conversationCipherProvider` out of `storage_providers.dart` into `app/di/app_providers.dart`. `boot.dart` and the recovery service provider already read it; update those imports. Tests that override it (six files) import the new path.

- [ ] **Step 3: Make the key-preferences provider a port**

`key_store_providers.dart` currently constructs `KeyPreferences` (a data class), which is R5. Convert it:

```dart
final keyPreferencesProvider = Provider<ApiKeyPreferences>(
  (ref) => throw UnimplementedError(
    'keyPreferencesProvider must be overridden in ProviderScope',
  ),
);
```

Install the adapter in `BootstrapResult.overrides` (boot already has the preferences instance):

```dart
keyPreferencesProvider.overrideWithValue(KeyPreferences(preferences)),
```

Test containers that exercise `ApiKeyNotifier.save` / `.clear` must add the same override with their mock preferences. Containers that only read `apiKeyProvider` without saving do not need it.

- [ ] **Step 4: Run the gates**

Analyze, full suite, boundary test. Expected: 0 issues, count unchanged. The R5 row for `key_store_providers.dart` must be removed and not treated as stale; `rg "core/data" lib/core/presentation` returns nothing.

Reword the allow-list header while you are there: a wave may add an exact row when clearing it would change behavior or require another task's file, and the row names the task that deletes it.

- [ ] **Step 5: Commit**

```bash
git add -A lib test
git commit -m "refactor(core): move provider declarations under core/presentation"
```

---

## Task 7: Split the shared AI module into layers (W2)

**Files:**
- Move: `lib/core/ai/ai_model.dart`, `ai_service.dart`, `base_url.dart` -> `lib/core/ai/domain/`
- Move: `lib/core/ai/api_config.dart` -> `lib/core/ai/domain/api_config.dart`
- Move: `lib/core/ai/river_ai_service.dart`, `sse_pump.dart`, `sse_protocol.dart`, `http_error_mapper.dart` -> `lib/core/ai/data/river/`
- Move: `lib/core/ai/ai_providers.dart`, `effective_model_provider.dart`, `max_tokens_provider.dart`, `system_prompt_provider.dart` -> `lib/core/ai/presentation/providers/`
- Modify: `lib/core/ai/presentation/providers/ai_providers.dart` (drop line 14's `export`, add the factory provider)
- Create: `lib/app/di/app_overrides.dart`
- Modify: `lib/app/boot.dart:580` (compose `appOverrides()` into the `ProviderScope`)

**Interfaces:**
- Produces: `final aiServiceFactoryProvider = Provider<AiService Function(ApiConfig)>((ref) => throw UnimplementedError('aiServiceFactoryProvider must be overridden in ProviderScope'));`
- Produces: `final aiServiceProvider = Provider<AiService>((ref) { final service = ref.watch(aiServiceFactoryProvider)(ref.watch(apiConfigProvider)); ref.onDispose(service.dispose); return service; });`
- Produces: `AiModel`, `AiService`, `ApiConfig`, `normalizeBaseUrl`, `validateBaseUrl`, `AiDefaults` at the new paths with unchanged symbols.

- [ ] **Step 1: Move the files**

```bash
git mv lib/core/ai/ai_model.dart lib/core/ai/domain/ai_model.dart
git mv lib/core/ai/ai_service.dart lib/core/ai/domain/ai_service.dart
git mv lib/core/ai/base_url.dart lib/core/ai/domain/base_url.dart
git mv lib/core/ai/api_config.dart lib/core/ai/domain/api_config.dart
git mv lib/core/ai/river_ai_service.dart lib/core/ai/data/river/river_ai_service.dart
git mv lib/core/ai/sse_pump.dart lib/core/ai/data/river/sse_pump.dart
git mv lib/core/ai/sse_protocol.dart lib/core/ai/data/river/sse_protocol.dart
git mv lib/core/ai/http_error_mapper.dart lib/core/ai/data/river/http_error_mapper.dart
git mv lib/core/ai/ai_providers.dart lib/core/ai/presentation/providers/ai_providers.dart
git mv lib/core/ai/effective_model_provider.dart lib/core/ai/presentation/providers/effective_model_provider.dart
git mv lib/core/ai/max_tokens_provider.dart lib/core/ai/presentation/providers/max_tokens_provider.dart
git mv lib/core/ai/system_prompt_provider.dart lib/core/ai/presentation/providers/system_prompt_provider.dart
```

- [ ] **Step 2: Rewrite imports**

Map every `package:chat_ai_app/core/ai/<file>.dart` to its new path. Note `base_url.dart` was also exported from `ai_providers.dart`; after deleting that `export`, consumers that relied on it must import `core/ai/domain/base_url.dart` directly (the settings screen and its widget).

Verify: `rg "core/ai/(ai_model|ai_service|base_url|api_config|river_ai_service|sse_pump|sse_protocol|http_error_mapper|ai_providers|effective_model_provider|max_tokens_provider|system_prompt_provider)\.dart" lib test` returns nothing.

- [ ] **Step 3: Remove direct data construction from the provider**

In `ai_providers.dart`, delete `import river_ai_service.dart;` and the `export base_url.dart;` line. Replace the `aiServiceProvider` body with the factory version in Interfaces. Add the factory provider above it.

Do not change any other provider.

Update `test/core/ai/ai_providers_test.dart` so every container that reads `aiServiceProvider` without a fake also overrides the factory:

```dart
aiServiceFactoryProvider.overrideWithValue(
  (ApiConfig config) => RiverAiService(config: config),
),
```

Add it to `_containerWith` and to the bare `ProviderContainer()` at the `aiServiceProvider` group. The group must keep asserting `isA<RiverAiService>()`.

Create `lib/app/di/app_overrides.dart` with the AI factory override only:

```dart
List<Override> appOverrides() => <Override>[
  aiServiceFactoryProvider.overrideWithValue(
    (ApiConfig config) => RiverAiService(config: config),
  ),
];
```

Change the `ProviderScope` in `lib/app/boot.dart:580` to `overrides: <Override>[...appOverrides(), ...result.overrides]`. The app must never read `aiServiceProvider` without an override from this point on.

- [ ] **Step 4: Run the gates**

Targeted: `flutter test test/core/ai`. Then analyze, full suite, boundary test. Expected: 0 issues, count unchanged. `core/ai/domain/**` must have no `flutter_riverpod`, `http`, `shared_preferences`, `flutter_secure_storage`, or `pointycastle` import; `core/ai/data/**` must have no `flutter_riverpod`.

- [ ] **Step 5: Commit**

```bash
git add -A lib test
git commit -m "refactor(ai): split the shared AI module into domain, data and presentation"
```

---

## Task 8: Move the chat entities and the store port (W3)

**Files:**
- Move: `lib/core/chat/message.dart` -> `lib/features/chat/domain/entities/message.dart`
- Move: `lib/core/storage/conversation.dart` -> `lib/features/chat/domain/entities/conversation.dart`
- Create: `lib/features/chat/domain/ports/conversation_store.dart` (interface only, copied from `conversation_store.dart`)
- Modify: `lib/core/storage/conversation_store.dart` (impl keeps implementing the port until Task 9)

**Interfaces:**
- Produces: `class Message` (same members, including `kMaxMessageChars`) at `features/chat/domain/entities/message.dart`.
- Produces: `class Conversation` (same members) at `features/chat/domain/entities/conversation.dart`.
- Produces: `abstract interface class ConversationStore` with exactly the current members: the five static key constants, `conversationKey(String id)`, `loadAll`, `saveAll`, `loadActiveId`, `saveActiveId`, `clear`, `migrateToEncrypted`.
- Produces: `const int maxHydratedConversations = 100;`, `String conversationStorageKey(String id)`, and `const String conversationStorageKeyPrefix` in the same port file, moved from the hydration mapper so the domain does not import a data file for them.

- [ ] **Step 1: Move the entities and the interface**

```bash
git mv lib/core/chat/message.dart lib/features/chat/domain/entities/message.dart
git mv lib/core/storage/conversation.dart lib/features/chat/domain/entities/conversation.dart
```

Create `features/chat/domain/ports/conversation_store.dart` by cutting the `abstract interface class ConversationStore` declaration out of `lib/core/storage/conversation_store.dart`, verbatim. Move `maxHydratedConversations`, `conversationStorageKey`, and `conversationStorageKeyPrefix` out of `conversation_hydration.dart` into the same port file, verbatim; the hydration mapper imports them. The impl file imports the new port and keeps `implements ConversationStore`.

- [ ] **Step 2: Rewrite imports**

- `package:chat_ai_app/core/chat/message.dart` -> `package:chat_ai_app/features/chat/domain/entities/message.dart`
- `package:chat_ai_app/core/storage/conversation.dart` -> `package:chat_ai_app/features/chat/domain/entities/conversation.dart`
- Imports of `core/storage/conversation_store.dart` that only need the interface -> `features/chat/domain/ports/conversation_store.dart`; ones that construct `PrefsConversationStore` keep the impl import until Task 9.

Verify: `rg "core/chat/message|core/storage/conversation.dart" lib test` returns nothing.

- [ ] **Step 3: Run the gates**

Targeted: `flutter test test/core/chat test/model test/core/storage`. Then analyze, full suite, boundary test. Expected: 0 issues, count unchanged.

- [ ] **Step 4: Commit**

```bash
git add -A lib test
git commit -m "refactor(chat): move the chat entities and store port into the feature domain"
```

---

## Task 9: Split the conversation store implementation and pin the storage keys (W3)

**Files:**
- Create: `lib/features/chat/data/datasources/prefs_conversation_store.dart` (impl + key constants + `PrefsConversationStore`)
- Create: `lib/features/chat/data/datasources/memory_conversation_store.dart`
- Move: `lib/core/storage/conversation_hydration.dart` -> `lib/features/chat/data/mappers/conversation_hydration.dart`
- Delete: `lib/core/storage/conversation_store.dart`, `lib/core/storage/memory_conversation_store.dart`
- Create: `test/features/chat/data/conversation_keys_test.dart`

**Interfaces:**
- Produces: `class PrefsConversationStore implements ConversationStore` at the new path, constructor `PrefsConversationStore(SharedPreferences preferences, {ConversationCipher? cipher})`.
- Produces: `class MemoryConversationStore implements ConversationStore` (unchanged constructor).
- Produces: `const int maxHydratedConversations = 100` and `conversationStorageKeyPrefix`/`conversationStorageKey` in the hydration mapper or the datasource, matching today's declarations.

- [ ] **Step 1: Write the key-literal guard test (must fail first)**

Create `test/features/chat/data/conversation_keys_test.dart`:

```dart
import 'package:chat_ai_app/features/chat/data/datasources/prefs_conversation_store.dart';
import 'package:chat_ai_app/features/chat/domain/ports/conversation_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('persisted key names never change', () {
    expect(ConversationStore.conversationsKey, 'chat.conversations');
    expect(ConversationStore.conversationIdsKey, 'chat.conversation_ids');
    expect(ConversationStore.activeIdKey, 'chat.active_conversation_id');
    expect(ConversationStore.deletedConversationIdsKey, 'chat.deleted_conversation_ids');
    expect(ConversationStore.conversationKeyPrefix, 'chat.conversation.');
    expect(ConversationStore.conversationKey('abc'), 'chat.conversation.abc');
  });
}
```

Run: `flutter test test/features/chat/data/conversation_keys_test.dart`
Expected: compile error — the datasource file does not exist yet.

- [ ] **Step 2: Move the implementation**

Cut `PrefsConversationStore` and the hydration helpers into the new files without changing bodies. The key constants stay on the `ConversationStore` interface (they are part of the port's persisted contract) and the impl file does not redefine them.

Move the hydration mapper with `git mv`; it imports `conversationStorageKey`, `conversationStorageKeyPrefix`, and `maxHydratedConversations` from the domain port and does not redefine them.

Also move the `HydratedConversations` typedef next to the port in `features/chat/domain/ports/conversation_store.dart`, and have the mapper import it. Otherwise `initial_chat_snapshot.dart` and the repository keep importing the data mapper for the typedef, creating avoidable R6/R3 rows.

Update the two allow-list annotations that currently say Task 18 for `core/data/keys/web_key_store.dart` and `features/settings/screens/settings_screen.dart` to name Tasks 13 and 11 (their real clearing points, per the Task 8 review).

- [ ] **Step 3: Rewrite imports and delete the old files**

Verify: `rg "core/storage/conversation_store|core/storage/memory_conversation_store|core/storage/conversation_hydration" lib test` returns nothing.

- [ ] **Step 4: Run the guard and the suites**

Run: `flutter test test/features/chat/data/conversation_keys_test.dart` — expected PASS.
Then targeted: `flutter test test/core/storage` (the conversation store tests still live there until Task 17), then analyze, full suite, boundary test. Expected: 0 issues, count unchanged.

- [ ] **Step 5: Commit**

```bash
git add -A lib test
git commit -m "refactor(chat): move conversation storage into the chat data layer"
```

---

## Task 10: Rename the conversation orchestrator and move the writer (W3)

**Files:**
- Move: `lib/features/chat/providers/conversation_repository.dart` -> `lib/features/chat/domain/services/conversation_service.dart`
- Move: `lib/features/chat/providers/conversation_writer.dart` -> `lib/features/chat/domain/services/conversation_writer.dart`
- Move: `lib/features/chat/providers/chat_state.dart` -> `lib/features/chat/domain/entities/chat_state.dart`
- Move: `lib/features/chat/providers/chat_history_window.dart` -> `lib/features/chat/domain/services/chat_history_window.dart`
- Create: `lib/features/chat/presentation/providers/conversation_providers.dart` (the service provider)
- Modify: every reference to `ConversationRepository` / `conversationRepositoryProvider`

**Interfaces:**
- Produces: `class ConversationService` with the current `ConversationRepository` API: `loadAll()`, `loadActiveId()`, `observe(List<Conversation>)`, `nowMs()`, `freshConversation()`, `maxConversations`, and the write/delete/rename methods it already exposes.
- Produces: `class ConversationWriter` at the domain services path with the same constructor and members. It imports only the store port, the entities, `dart:developer` and `core/utils/debug_log.dart`.
- Produces: `class ChatState` at `features/chat/domain/entities/chat_state.dart` and `ChatHistoryWindow` at `features/chat/domain/services/chat_history_window.dart`, unchanged.
- Produces: `final conversationServiceProvider = Provider<ConversationService>((ref) => ConversationService(ref.watch(conversationStoreProvider)));`

- [ ] **Step 1: Move and rename with the analyzer**

```bash
git mv lib/features/chat/providers/conversation_repository.dart lib/features/chat/domain/services/conversation_service.dart
git mv lib/features/chat/providers/conversation_writer.dart lib/features/chat/domain/services/conversation_writer.dart
git mv lib/features/chat/providers/chat_state.dart lib/features/chat/domain/entities/chat_state.dart
git mv lib/features/chat/providers/chat_history_window.dart lib/features/chat/domain/services/chat_history_window.dart
```

Rename the class `ConversationRepository` -> `ConversationService` and its constructor. Rename the file-local variables/types at call sites. Do not change behavior or method bodies.

Cut `conversationRepositoryProvider` (line 283) out of the service file into `features/chat/presentation/providers/conversation_providers.dart` and rename it `conversationServiceProvider`, returning `ConversationService`. The analyzer names every call site that still uses the old name.

- [ ] **Step 2: Run the gates**

Analyze (it names every call site that still says `ConversationRepository`), fix, then full suite and boundary test. Expected: 0 issues, count unchanged.

- [ ] **Step 3: Commit**

```bash
git add -A lib test
git commit -m "refactor(chat): rename the conversation orchestrator and move the writer"
```

---

## Task 11: Move the chat presentation layer (W3)

**Files:**
- Move: `lib/features/chat/providers/*` (remaining files) -> `lib/features/chat/presentation/providers/`
- Move: `lib/features/chat/screens/*` -> `lib/features/chat/presentation/screens/`
- Move: `lib/features/chat/widgets/*` -> `lib/features/chat/presentation/widgets/`
- Modify: `lib/features/chat/presentation/providers/conversation_providers.dart` (add the store and migration providers)
- Create: `lib/features/chat/presentation/widgets/chat_migration_tile.dart`
- Modify: `lib/app/app.dart` (inject the new tile next to `ChatDataTile`)
- Modify: `lib/features/settings/screens/settings_screen.dart` (remove the migration banner and its action)

**Interfaces:**
- Produces: all current chat provider/screen/widget symbols under `features/chat/presentation/`, with unchanged names and types.
- Produces: `conversationStoreProvider` now declares `Provider<ConversationStore>` that throws `'conversationStoreProvider must be overridden by boot so saved conversations use the resolved encryption key.'`
- Produces: `class ChatMigrationTile extends ConsumerStatefulWidget` that watches `conversationMigrationFailedProvider`, renders the same banner (`SettingsEncryptionMigrationBanner` is in `settings_sections.dart`; move that widget into the chat tile or duplicate its exact layout there) and calls `store.migrateToEncrypted()` then `status.report(!migrated)`, with the same snackbar on failure.

- [ ] **Step 1: Move the files**

Use `git mv` per file (13 widgets, 2 screens, the remaining 10 providers). Keep the file names unchanged.

- [ ] **Step 2: Rewrite imports**

`package:chat_ai_app/features/chat/providers/` -> `.../features/chat/presentation/providers/`, same for `screens/` and `widgets/`.

- [ ] **Step 3: Move the chat-owned providers out of the core provider file**

Cut `conversationStoreProvider`, `initialConversationMigrationFailedProvider` and `conversationMigrationFailedProvider` from `core/presentation/providers/storage_providers.dart` into `features/chat/presentation/providers/conversation_providers.dart`. Keep `sharedPreferencesProvider` in core; `conversationCipherProvider` already lives in `app/di/app_providers.dart` from Task 6.

Update `app/boot.dart` (`BootstrapResult.overrides`) and any test that overrides those providers to import them from the new chat presentation path.

Settings must not import chat presentation (R2). Relocate the "retry encryption" banner and its `_retryMigration` action out of `settings_screen.dart` into `features/chat/presentation/widgets/chat_migration_tile.dart`, injected through the existing `extraTiles` seam in `app/app.dart` next to `ChatDataTile`. Remove the settings allow-list row; do not re-key it to the new provider path. Delete the now-unused imports and state fields from `SettingsScreen`.

`SettingsEncryptionMigrationBanner` currently lives in `settings/widgets/settings_sections.dart`. Move that widget into the chat tile file (verbatim layout and strings) so chat does not import settings.

- [ ] **Step 4: Run the gates**

Targeted: `flutter test test/features/chat`. Then analyze, full suite, boundary test. Expected: 0 issues, count unchanged. The allow-list rows for chat are now removable; delete them and re-run the boundary test.

- [ ] **Step 5: Commit**

```bash
git add -A lib test
git commit -m "refactor(chat): move the chat presentation layer under features/chat/presentation"
```

---

## Task 12: Split notifications into domain, data and presentation (W4)

**Files:**
- Move: `lib/features/notifications/notification_service.dart` -> `lib/features/notifications/domain/services/notification_service.dart`
- Create: `lib/features/notifications/domain/ports/notification_platform.dart` (the `NotificationPlatform` interface)
- Move: `lib/features/notifications/platform_notifications.dart` -> `lib/features/notifications/data/platform_notifications.dart` (impl only)
- Create: `lib/features/notifications/domain/entities/reminder_settings.dart` (`ReminderSnapshot` + `ReminderSettings`)
- Create: `lib/features/notifications/domain/ports/reminder_store.dart` (`ReminderStore` interface)
- Move: `lib/features/notifications/reminder_store.dart` impl -> `lib/features/notifications/data/prefs_reminder_store.dart`
- Move: `lib/features/notifications/reminder_settings_provider.dart` -> `lib/features/notifications/presentation/providers/reminder_settings_provider.dart`
- Move: `lib/features/notifications/reminder_settings_tile.dart` -> `lib/features/notifications/presentation/widgets/reminder_settings_tile.dart`
- Create: `lib/features/notifications/presentation/providers/notification_providers.dart`
- Modify: `lib/app/di/app_overrides.dart` (add the notification overrides)
- Create: `test/features/notifications/reminder_keys_test.dart`

**Interfaces:**
- Produces: `abstract class NotificationPlatform` (same members) in `domain/ports/notification_platform.dart`.
- Produces: `class FlutterLocalNotificationsPlatform implements NotificationPlatform` in `data/platform_notifications.dart`.
- Produces: `abstract class ReminderStore` (same constants and methods) in `domain/ports/reminder_store.dart`.
- Produces: `class PrefsReminderStore implements ReminderStore` with constructor `PrefsReminderStore(SharedPreferences prefs)`.
- Produces: `final notificationPlatformProvider = Provider<NotificationPlatform>((ref) => throw UnimplementedError('notificationPlatformProvider must be overridden in ProviderScope'));`
- Produces: `final reminderStoreProvider = Provider<ReminderStore>((ref) => throw UnimplementedError('reminderStoreProvider must be overridden in ProviderScope'));`
- Produces: `final notificationServiceProvider = Provider<NotificationService>((ref) => NotificationService(platform: ref.watch(notificationPlatformProvider)));`
- Produces: `class NotificationService` in `domain/services/`; it keeps its `NotificationPlatform` dependency and must not import `flutter_local_notifications`.

- [ ] **Step 1: Write the reminder-key guard test (fails first)**

```dart
import 'package:chat_ai_app/features/notifications/domain/ports/reminder_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reminder preference keys never change', () {
    expect(ReminderStore.enabledKey, 'notifications.reminder_enabled');
    expect(ReminderStore.timeKey, 'notifications.reminder_time');
    expect(ReminderStore.hourKey, 'notifications.reminder_hour');
    expect(ReminderStore.minuteKey, 'notifications.reminder_minute');
    expect(ReminderStore.languageKey, 'notifications.reminder_language');
    expect(ReminderStore.copyKey, 'notifications.reminder_copy');
    expect(ReminderStore.cleanupKey, 'notifications.reminder_cleanup_pending');
  });
}
```

Run it. Expected: compile error until the port file exists.

- [ ] **Step 2: Split and move**

Move the classes into the files listed above without changing bodies. `notification_service.dart` currently imports `platform_notifications.dart`; change it to import the port.

- [ ] **Step 3: Add the notification overrides to the composition root**

`app/di/app_overrides.dart` already exists from Task 7 with the AI factory. Add:

```dart
notificationPlatformProvider.overrideWithValue(
  FlutterLocalNotificationsPlatform(),
),
reminderStoreProvider.overrideWith(
  (ref) => PrefsReminderStore(ref.watch(sharedPreferencesProvider)),
),
```

The `ProviderScope` in `boot.dart` already composes `appOverrides()`; no further wiring change is needed. The app must run with no port left un-overridden after this task.

- [ ] **Step 4: Rewrite imports and run the gates**

Targeted: `flutter test test/features/notifications test/app/reminder_reconciler_test.dart`. Then the guard test, analyze, full suite, boundary test. Expected: 0 issues, count unchanged. `data/platform_notifications.dart` must not import `flutter_riverpod`.

- [ ] **Step 5: Commit**

```bash
git add -A lib test
git commit -m "refactor(notifications): split the reminder feature into layers"
```

---

## Task 13: Split recovery, dedupe the dialog, add the key verifier (W4)

**Files:**
- Move: `lib/core/storage/recovery_code_service.dart` -> `lib/features/recovery/data/recovery_code_service.dart`
- Move: `lib/features/recovery/recovery_code_gate.dart` -> `lib/features/recovery/presentation/screens/recovery_code_gate.dart`
- Move: `lib/features/recovery/recovery_code_tile.dart` -> `lib/features/recovery/presentation/widgets/recovery_code_tile.dart`
- Move: `lib/features/recovery/web_encryption_gate.dart` -> `lib/app/shell/web_encryption_gate.dart`
- Move: `lib/features/recovery/`'s `_WebResetKeyStore` -> `lib/core/data/keys/web_reset_key_store.dart`
- Create: `lib/features/recovery/domain/ports/recovery_service.dart`
- Create: `lib/features/recovery/presentation/providers/recovery_providers.dart`
- Create: `lib/features/recovery/presentation/widgets/recovery_code_dialog.dart`
- Create: `lib/core/domain/ports/conversation_key_verifier.dart`
- Create: `lib/features/chat/data/datasources/conversation_key_verifier_impl.dart`
- Create: `lib/features/chat/data/datasources/conversation_envelope_reader.dart`
- Create: `test/architecture/single_recovery_dialog_test.dart`

**Interfaces:**
- Produces: `abstract interface class RecoveryService { bool get isConfigured; bool get isSkipped; String? get wrapped; String generateCode(); Future<bool> configure(String code); Future<bool> skip(); }`
- Produces: `class RecoveryCodeService implements RecoveryService` with constructor `RecoveryCodeService({required ConversationCipher? cipher, required SharedPreferences preferences, KeyWrap? keyWrap, Random? random})` and the same behavior.
- Produces: `Future<bool> restoreConversationKeyFromCode({required SharedPreferences preferences, required String code, required ConversationKeyVerifier verifier, ConversationKeyStore? conversationKeyStore, KeyWrap? keyWrap})` — the verifier is the only new parameter; boot supplies `ConversationKeyVerifierImpl`.
- Produces: `abstract interface class ConversationKeyVerifier { bool opensWithKey(Uint8List key); }`
- Produces: `bool conversationKeyOpens(SharedPreferences preferences, Uint8List key, {ConversationCipher Function(Uint8List)? cipherFactory})` — the single implementation both call sites use.
- Produces: `class ConversationKeyVerifierImpl implements ConversationKeyVerifier` constructed with `(SharedPreferences preferences, ConversationCipher Function(Uint8List) cipherFactory)`, delegating to `conversationKeyOpens`.
- Produces: one `RecoveryCodeDialog({required Future<bool> Function(String code) onSubmit})` widget used by both the boot loader and the recovery gate.
- Produces: `final recoveryCodeServiceProvider = Provider<RecoveryService>((ref) => throw UnimplementedError('recoveryCodeServiceProvider must be overridden in ProviderScope'));` in `features/recovery/presentation/providers/recovery_providers.dart`.

- [ ] **Step 1: Write the single-dialog guard test (fails first)**

```dart
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('exactly one recovery code dialog exists', () {
    final hits = <String>[];
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final text = entity.readAsStringSync();
      if (text.contains('class _RecoveryCodeDialog') ||
          text.contains('class RecoveryCodeDialog')) {
        hits.add(entity.path.replaceAll('\\', '/'));
      }
    }
    expect(hits, hasLength(1), reason: hits.join('\n'));
  });
}
```

Run it. Expected: FAIL with two hits.

- [ ] **Step 2: Extract the dialog**

Copy the boot version (`boot.dart:776-803` region) into `recovery_code_dialog.dart` as a public `RecoveryCodeDialog` with a single `onSubmit` callback. Replace the boot usage and the gate usage with this widget. Do not change the dialog's strings, autofocus, capitalization, or error text.

- [ ] **Step 3: Add the verifier and remove the key-prefix scan**

Create `ConversationEnvelopeReader` that returns every stored string under the conversation key prefix plus the legacy key. Create `ConversationKeyVerifierImpl` that delegates to `conversationKeyOpens` with the injected cipher factory; it returns true when any envelope opens, or when no exact envelope exists.

Move `WebKeyStore.hasEncryptedRecords` out of `core/data/keys/web_key_store.dart` into the envelope reader (the gate may import `features/chat/data/` because it lands in `app/shell/`), and remove the R1 allow-list row for `web_key_store -> chat port`. The reader must preserve the exact prefix/legacy-key check and the envelope-like test.

Replace `_candidateOpensSavedData` in `recovery_code_service.dart` with a call to `verifier.opensWithKey(key)`. `restoreConversationKeyFromCode` takes the verifier as a required parameter; boot constructs `ConversationKeyVerifierImpl(preferences, (key) => ConversationCipher(key))`. Recovery data must not import chat data — only the `core/domain` port.

The web gate runs **outside** the `ProviderScope` (it is the pre-boot screen), so it cannot read Riverpod ports. Keep it constructing `ConversationCipher` directly — `app/shell/` is allowed to — but replace its inline loop with the shared `conversationKeyOpens` helper imported from `features/chat/data/datasources/`. That removes the duplicated verification logic without inventing a scope.

- [ ] **Step 4: Move the web gate to `app/shell/`**

`git mv lib/features/recovery/web_encryption_gate.dart lib/app/shell/web_encryption_gate.dart`. Move `_WebResetKeyStore` to `core/data/keys/web_reset_key_store.dart` as a public class. Update the boot import.

- [ ] **Step 5: Wire the service port**

Move `recoveryCodeServiceProvider` out of `recovery_code_service.dart` into `features/recovery/presentation/providers/recovery_providers.dart` and declare it as a throwing `Provider<RecoveryService>`.

`BootstrapResult.overrides` overrides it with `RecoveryCodeService(cipher: conversationCipher, preferences: preferences)`. Tests that override it with a concrete service keep working because `RecoveryCodeService implements RecoveryService`.

Rewrite every import of the moved recovery files in `lib/` and `test/`.

- [ ] **Step 6: Run the gates**

Run the dialog guard — expected PASS with one hit. Targeted: `flutter test test/features/recovery test/app/boot_recovery_test.dart test/app/encryption_boot_test.dart test/app/boot_web_mode_test.dart test/features/recovery/web_encryption_gate_test.dart`. Then analyze, full suite, boundary test. Expected: 0 issues, count unchanged.

Run: `rg "conversationKeyPrefix|ConversationStore" lib/features/recovery`
Expected: no output.

- [ ] **Step 7: Commit**

```bash
git add -A lib test
git commit -m "refactor(recovery): split the feature, dedupe the dialog, add the key verifier"
```

---

## Task 14: Move auth and settings presentation (W5)

**Files:**
- Move: `lib/features/auth/onboarding_provider.dart` -> `lib/features/auth/presentation/providers/onboarding_provider.dart`
- Move: `lib/features/auth/screens/onboarding_screen.dart` -> `lib/features/auth/presentation/screens/onboarding_screen.dart`
- Move: `lib/features/settings/locale_provider.dart` -> `lib/features/settings/presentation/providers/locale_provider.dart`
- Move: `lib/features/settings/screens/settings_screen.dart` -> `lib/features/settings/presentation/screens/settings_screen.dart`
- Move: `lib/features/settings/widgets/settings_sections.dart` -> `lib/features/settings/presentation/widgets/settings_sections.dart`

**Interfaces:**
- Produces: `onboardingCompletedProvider`, `OnboardingStatusNotifier`, `localeProvider`, `LocaleNotifier`, `SettingsScreen`, `SettingsSections` at the new paths with unchanged symbols.

- [ ] **Step 1: Move and rewrite**

Use `git mv` for the five files, then replace the five import prefixes with their `presentation/` variants.

Verify: `rg "features/auth/(screens|onboarding_provider)|features/settings/(screens|widgets|locale_provider)" lib test` returns nothing.

- [ ] **Step 2: Run the gates**

Targeted: `flutter test test/features/settings test/onboarding_screen_test.dart test/home_screen_test.dart`. Then analyze, full suite, boundary test. Expected: 0 issues, count unchanged.

- [ ] **Step 3: Commit**

```bash
git add -A lib test
git commit -m "refactor(auth,settings): move both features under presentation"
```

---

## Task 15: Split `boot.dart` and centralize the composition root (W5)

**Files:**
- Create: `lib/app/bootstrap/bootstrap.dart` (the two typedefs and every top-level boot function: `bootstrapApp`, the web bootstrap, `_decodeInBackground`, `_validateConversationKey`, `resetConversationStorageData`, `_repairPreferences`)
- Create: `lib/app/bootstrap/bootstrap_result.dart` (`BootstrapResult` + `overrides`)
- Create: `lib/app/shell/boot_loader.dart` (`BootLoader`, `_BootLoaderState`, `_StartupErrorScreen`)
- Delete: `lib/app/boot.dart`
- Modify: `lib/main.dart`, `lib/app/shell/web_encryption_gate.dart`, the four `test/app/boot*` tests (imports)
- Create: `test/app/app_overrides_test.dart`

**Interfaces:**
- Consumes: `appOverrides()` from `lib/app/di/app_overrides.dart` (created in Task 7, extended in Task 12).
- Produces: `typedef Bootstrap = Future<BootstrapResult> Function();`
- Produces: `typedef WebBootstrap = Future<BootstrapResult> Function({required Uint8List? webKey, required bool sessionOnly});`
- Produces: `Future<BootstrapResult> bootstrapApp()` and `class BootstrapResult` with the current fields and `List<Override> get overrides`.
- Produces: `class BootLoader extends StatefulWidget` with the current constructor.
- Produces: the `ProviderScope` inside `BootLoader` keeps `overrides: <Override>[...appOverrides(), ...result.overrides]`.

- [ ] **Step 1: Write the provider-resolution test (fails first)**

```dart
import 'package:chat_ai_app/app/di/app_overrides.dart';
import 'package:chat_ai_app/app/shell/boot_loader.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/ai_providers.dart';
import 'package:chat_ai_app/core/presentation/providers/storage_providers.dart';
import 'package:chat_ai_app/features/notifications/presentation/providers/notification_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('the split shell exposes BootLoader and every port resolves', () async {
    expect(BootLoader, isNotNull);
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: <Override>[
        sharedPreferencesProvider.overrideWithValue(prefs),
        ...appOverrides(),
      ],
    );
    addTearDown(container.dispose);
    expect(container.read(aiServiceFactoryProvider), isNotNull);
    expect(container.read(notificationPlatformProvider), isNotNull);
    expect(container.read(reminderStoreProvider), isNotNull);
  });
}
```

Run it. Expected: compile error — `app/shell/boot_loader.dart` does not exist yet.

- [ ] **Step 2: Split the file**

Move declarations by name, not by stale line number: `boot.dart` is now 744 lines after the dialog extraction. `bootstrap_result.dart` owns `BootstrapResult`; `bootstrap.dart` owns the typedefs and every top-level function (including `resetConversationStorageData`, which the web gate imports); `boot_loader.dart` owns `BootLoader`, `_BootLoaderState` and `_StartupErrorScreen`.

The `_RecoveryCodeDialog` copy is already deleted by Task 13; import the shared dialog.

- [ ] **Step 3: Carry the composition root into the shell**

The `ProviderScope` that Task 12 wired in `boot.dart:580` moves verbatim into `BootLoader.build` in `boot_loader.dart`; it keeps `[...appOverrides(), ...result.overrides]`. No new wiring is introduced in this task.

`BootstrapResult.overrides` keeps overriding the boot-owned ports: preferences, conversation store, cipher, key store, key preferences, recovery service, initial snapshots.

- [ ] **Step 4: Rewrite imports and run the gates**

Targeted: `flutter test test/app test/features/chat/initial_hydration_test.dart`. Then analyze, full suite, boundary test. Expected: 0 issues, count unchanged.

- [ ] **Step 5: Commit**

```bash
git add -A lib test
git commit -m "refactor(app): split bootstrap from the app shell and wire DI at the root"
```

---

## Task 16: Move the app listeners (W5)

**Files:**
- Move: `lib/app/persistence_failure_listener.dart` -> `lib/app/listeners/persistence_failure_listener.dart`
- Move: `lib/app/reminder_reconciler.dart` -> `lib/app/listeners/reminder_reconciler.dart`
- Move: `lib/app/routes.dart` -> `lib/app/routing/routes.dart`
- Move: `lib/app/links.dart` -> `lib/app/routing/links.dart`

**Interfaces:**
- Produces: `PersistenceFailureListener`, `ReminderReconciler`, `AppRoutes`/route constants, `kPrivacyPolicyUrl` at the new paths with unchanged symbols.

- [ ] **Step 1: Move and rewrite**

```bash
git mv lib/app/persistence_failure_listener.dart lib/app/listeners/persistence_failure_listener.dart
git mv lib/app/reminder_reconciler.dart lib/app/listeners/reminder_reconciler.dart
git mv lib/app/routes.dart lib/app/routing/routes.dart
git mv lib/app/links.dart lib/app/routing/links.dart
```

Replace the four import paths in `lib/` and `test/`.

- [ ] **Step 2: Run the gates**

Targeted: `flutter test test/app`. Then analyze, full suite, boundary test. Expected: 0 issues, count unchanged.

- [ ] **Step 3: Commit**

```bash
git add -A lib test
git commit -m "refactor(app): group routing and lifecycle listeners"
```

---

## Task 17: Mirror the test tree (W6)

**Files:** every test file whose subject moved, per spec §10, plus the layer folders.

**Interfaces:**
- Produces: `test/` mirrors `lib/`; helper and fixture files keep their relative reachability.

- [ ] **Step 1: Pre-check basename collisions**

Run:

```powershell
Get-ChildItem -Recurse -File test -Include *_test.dart |
  Group-Object Name |
  Where-Object Count -gt 1 |
  Select-Object Name, Count
```

Expected: only the known pair `home_screen_test.dart` (root and `test/features/chat/`). If any other collision appears, stop and record it in the plan before moving.

- [ ] **Step 2: Move the files**

Apply spec §10 plus the layer folder for every subject that moved:

- `test/onboarding_screen_test.dart` -> `test/features/auth/presentation/screens/onboarding_screen_test.dart`
- `test/home_screen_test.dart` -> `test/features/chat/presentation/screens/home_screen_flow_test.dart`
- `test/model/message_test.dart` -> `test/features/chat/domain/entities/message_test.dart`
- `test/core/chat/message_json_test.dart` -> `test/features/chat/domain/entities/message_json_test.dart`
- `test/theme/*` -> `test/core/presentation/theme/*`
- `test/core/utils/app_colors_test.dart` -> `test/core/presentation/theme/app_colors_test.dart`
- conversation store tests -> `test/features/chat/data/datasources/`
- hydration/writer tests -> `test/features/chat/data/{mappers,writers}/`
- cipher/secret-wrap tests -> `test/core/data/crypto/`
- key store tests -> `test/core/data/keys/`
- `test/core/storage/storage_providers_test.dart` -> `test/features/chat/presentation/providers/` (after Task 11 the migration-status notifier lives with chat)
- `test/core/ai/river/*` -> `test/core/ai/data/river/*`
- remaining AI tests -> `test/core/ai/{domain,data,presentation}/...` matching the subject
- `test/features/settings/system_prompt_provider_test.dart` -> `test/core/ai/presentation/providers/`
- chat tests -> `test/features/chat/presentation/...` matching the subject
- notifications/recovery tests -> their new layer folders
- `test/app/web_encryption_gate_test.dart` (move from `test/features/recovery/`)

Use `git mv` so history follows.

- [ ] **Step 3: Fix relative imports**

Every moved file's `../helpers/...` and `../../helpers/...` paths change with depth. The analyzer reports each unresolved import. Fix them by recomputing the relative path to `test/helpers/`, `test/features/notifications/fake_notification_platform.dart`, and `test/core/ai/river/river_test_support.dart`.

- [ ] **Step 4: Run the full gates**

Analyze, full suite, format. Expected: 0 issues, all pass, **count equal to the baseline**. A lower count means a file was overwritten by a collision or a `git mv` failed — stop and recover from `git status`.

- [ ] **Step 5: Commit**

```bash
git add -A test
git commit -m "docs(arch): mirror the test tree to the new layers"
```

---

## Task 18: Drop the allow-list, sync the docs, close the campaign (W6)

**Files:**
- Delete: `test/architecture/legacy_allowlist.dart`
- Modify: `test/architecture/layer_boundaries_test.dart` (remove the allow-list import and argument)
- Modify: `README.md` (project-structure block)
- Modify: `CONTRIBUTING.md` (add the layer rule and the boundary test to the gate list)
- Modify: `docs/architecture/migration-log.md` (closing row)

**Interfaces:**
- Produces: `findViolations(graph)` with no allow-list parameter; the test fails on any violation.

- [ ] **Step 1: Delete the allow-list and prove the tree is clean**

Remove `kLegacyViolations` and the parameter. Run `flutter test test/architecture/layer_boundaries_test.dart`. Expected: PASS with zero violations. If it fails, fix the reported import — do not re-add an exemption.

- [ ] **Step 2: Rewrite the README structure block**

Replace the `## Project structure` block with the tree from spec §4, trimmed to the folders that actually exist (`find lib -type d`). Keep the state-management and navigation sentences.

- [ ] **Step 3: Update CONTRIBUTING**

Add to the gate list: `flutter test test/architecture/layer_boundaries_test.dart`, and one paragraph: presentation may not import `data/`; only `app/` constructs adapters; new ports go in `domain/ports` and are overridden in `app/di/app_overrides.dart` or `BootstrapResult.overrides`.

Then run `rg "app/(persistence_failure_listener|reminder_reconciler|routes|links)\\.dart" README.md CONTRIBUTING.md RECOVERY_PLAN.md` and fix every hit to the new `app/listeners/` or `app/routing/` path. Keep `CHANGELOG.md` as-is (historical record).

- [ ] **Step 4: Run the final gates and record the counts**

Run all four gates. Update the migration log with the W6 row and the measured counts. Compare to the baseline and state the delta explicitly (expected: 0).

- [ ] **Step 5: Commit**

```bash
git add -A lib test docs README.md CONTRIBUTING.md
git commit -m "docs(arch): drop the boundary allow-list and sync the structure docs"
```

- [ ] **Step 6: Report**

Produce a final report: commit list, per-wave gate results, final test count vs baseline, `rg` proofs for the duplicate dialog and the recovery coupling, and `git status` (must be clean). No push.

---

## Self-review notes

- **Spec coverage:** every spec section maps to a task — rules (§5) to Task 1; file mapping (§6) to Tasks 3-16; enforcement (§7) to Tasks 1/18; waves (§9) to the task groups; test mapping (§10) to Task 17; success criteria (§12) to Task 18 Step 4.
- **Deliberate deviations from spec v1** are recorded in spec §14 and applied here: no `ThemePreferences`/`LocalePreferences`/`AiSettingsStore`; `conversation_key_verifier` instead of `local_data_reset`; web gate under `app/shell/`.
- **No `AppFailure` / `Clock`** abstractions are introduced.
- **Count guard:** Tasks 2, 3-16, and 17 each compare against the Task 2 baseline; a delta is a stop condition.

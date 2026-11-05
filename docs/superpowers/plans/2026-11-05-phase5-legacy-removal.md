# Phase 5 — Remove the pre-rewrite AI path

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans. Steps use checkbox (`- [ ]`) syntax.

**Goal:** Delete the old `AiService` path, its fixed limits and `CoreFlags.useNewAiCore`, leaving the gateway as the only AI path, with no behavior change in streaming, errors, retry, persistence or UI.

**Why staged:** the old path is the default in **33 test files** through `FakeAiService`; deleting it first would leave the branch red and hide real regressions. The migration is mechanical but must be done in green batches.

**Owner decision:** approved on 2026-11-05 — rollback via `--dart-define=USE_NEW_AI_CORE=false` is intentionally dropped.

## Inventory (source verified 2026-11-05)

| Symbol | lib files | test files |
|---|---|---|
| `AiService` | 6 | 39 |
| `AiErrorType` | 7 | 20 |
| `ChatHistoryWindow` | 2 | 3 |
| `MaxTokensNotifier` | 2 | 3 |
| `useNewAiCore` | 3 | 2 |
| `FakeAiService` | 0 | 33 |

Shared types that must survive: `AiReply` (used by `AiGateway.complete` and the vision describer), `AiModel`/`AiModel.fromId` (catalog), `AiRole`, `AiMessage`, `AiPart`.

## Global constraints

- Every stage ends green: `dart format`, `flutter analyze --no-pub`, full `flutter test --no-pub`.
- No test may be deleted unless it tests only the removed path; list every deletion in the commit message and the ledger.
- Do not change request wire behavior, retry policy, stream mapping or persistence rules.
- Keep `CoreFlags.useNewStorage`; only `useNewAiCore` goes away.
- No push until the last stage passes the full gates and the owner opens a push window.

## Stage 1: Gateway test harness (no behavior change)

**Files:**
- Create: `test/helpers/fake_ai_gateway.dart` — implements `AiGateway` with the same knobs as `FakeAiService` (`models`, `reply`, `error`, `streamChunks` translated to `AiEvent`s, completers, counters).
- Modify: `test/helpers/chat_container.dart` — add `AiGateway? gateway`; when present, override `aiGatewayProvider` instead of `aiServiceProvider`.
- Modify: `test/helpers/home_harness.dart` — same optional gateway.

- [ ] Write a self-test for the fake (models, answer, error, stream, counters).
- [ ] Run → PASS.
- [ ] Commit `test(ai): add the gateway fake harness`.

## Stage 2: Migrate tests in batches

**Order (5–8 files per commit):**
1. `test/features/chat/presentation/providers/*` (chat provider, gateway request, turn runner, streaming, performance, regressions).
2. `test/features/chat/presentation/screens/*` and `widgets/*` (home flow/order, composer, edit, retry, truncation, stop).
3. `test/features/chat/domain/*` (system prompt, persistence, history window).
4. `test/features/settings/*`, `test/features/localization_test.dart`, `test/app/*`, `test/ui/*`.

**Mechanical rules:**
- `FakeAiService` → `FakeAiGateway`.
- `AiReply`/`AiStreamEvent` fixtures → `AiEvent.delta` / `AiEvent.finished` / `AiEvent.failure`.
- `AiException(AiErrorType.x)` → `AiErrorException(AiError(AiErrorKind.x))`.
- Any test asserting the old 40-turn/24k window or the 512–4096 dropdown is legacy-only: delete it and name it in the commit.

- [ ] Batch 1; gates; commit `test(chat): migrate providers to the gateway fake`.
- [ ] Batch 2; gates; commit `test(chat): migrate screens and widgets`.
- [ ] Batch 3; gates; commit `test(chat): migrate domain tests`.
- [ ] Batch 4; gates; commit `test(app): migrate settings and shell tests`.

## Stage 3: Model catalog through the gateway

**Files:**
- Modify: `lib/core/ai/presentation/providers/ai_providers.dart` — `aiModelsProvider` calls `ref.watch(aiGatewayProvider).listModels()`.
- Modify: `test/features/chat/presentation/widgets/model_picker_test.dart` and any catalog tests.

- [ ] Run model-picker tests → PASS.
- [ ] Commit `refactor(ai): list models through the gateway`.

## Stage 4: Make the gateway unconditional

**Files:**
- Modify: `lib/app/di/app_overrides.dart` — always install the gateway; remove the `if (resolved.useNewAiCore)` guards.
- Modify: `lib/app/di/core_flags.dart` — delete `useNewAiCore`.
- Modify: `lib/app/bootstrap/bootstrap.dart` / `bootstrap_result.dart` — remove flag-derived AI wiring.
- Modify: `lib/features/chat/presentation/providers/chat_provider.dart` — delete `_gatewayOrNull` fallback and the old `_runner.run` branch.
- Modify: `lib/features/settings/presentation/screens/settings_screen.dart` — remove `_gatewayActive` (always true).

- [ ] Update the two `core_flags` tests.
- [ ] Gates; commit `refactor(ai): make the gateway the only path`.

## Stage 5: Delete the legacy code

**Files (delete):**
- `lib/core/ai/domain/ai_service.dart` — move `AiReply` to a small `ai_reply.dart` first.
- `lib/core/ai/data/river/river_ai_service.dart`.
- `lib/features/chat/domain/services/chat_history_window.dart` + `historyFor`.
- `lib/core/ai/presentation/providers/max_tokens_provider.dart`.
- `SettingsMaxTokensSection` + its ARB keys (both locales).
- `ChatTurnRunner.run` + `StreamCapture` (keep `ActiveRequest<T>` for the gateway).
- `FakeAiService` test helper and `aiServiceFactoryProvider`.

- [ ] `rg` for every symbol → zero references.
- [ ] Full suite; list deleted legacy-only tests in the commit body.
- [ ] Commit `refactor(ai): remove the pre-rewrite ai service`.

## Stage 6: Docs and close-out

- [ ] README: remove the flag-off/legacy limits paragraph; note the gateway is the only path.
- [ ] CONTRIBUTING: remove the rollback build command and update counts.
- [ ] `docs/architecture/migration-log.md`: Phase 5 entry with gates.
- [ ] Full gates: format, analyze, full test, build_runner, debug APK, web.
- [ ] Commit `docs: record phase 5`; push on the owner's GO.

## Review focus

1. **No behavior drift** — same stream mapping, error codes, one write per answer.
2. **No lost coverage** — every deleted test is legacy-only and named.
3. **No stale UI** — the answer-length dropdown, max-token provider and 40/24k copy are gone in both locales.
4. **Storage flag intact** — `USE_NEW_STORAGE=false` still boots the prefs path.

## Stop conditions

- A migrated test changes behavior rather than syntax → stop and report; do not "fix" the test to match a wrong result.
- Any request-shape diff in `AiRequest`/wire tests → stop.
- Full suite below baseline minus explicitly deleted legacy tests → stop.

# Core Rewrite — Foundation, AI Core and Storage — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Land Phases 0–2 of the core rewrite: the Drift/SQLite foundation, the new AI transport with retry/context/error handling, and the new encrypted paginated storage with a lossless migration from SharedPreferences — all behind `CoreFlags` with the old layers intact.

**Architecture:** Strangler. New ports (`AiGateway`, `ConversationRepository`, `FieldCipher`) live in `domain/`; new adapters live in `data/`; `app/di` chooses old or new via `CoreFlags`. With every flag off, behavior and UI are identical to `89c53d8`. Phases 3–4 (input pipeline, Advanced settings/state) get separate plans after this one lands.

**Tech Stack:** Flutter 3.47.5 / Dart 3.13.4, Riverpod 2.6, Drift + `drift_flutter`, `sqlite3`/`winsqlite3` for host tests, `http`, `pointycastle` (existing AES-256-GCM), `shared_preferences` (legacy store + web fallback).

**Spec:** `docs/superpowers/specs/2026-11-04-core-rewrite-design.md`

## Global Constraints

- Android-first. Web must keep compiling via the conditional storage import; never add Drift WASM assets in this plan.
- `CoreFlags` default to `false`. With all flags off, behavior, tests and UI are byte-identical to HEAD `89c53d8`.
- No UI redesign. Screens/widgets/theme/l10n keep their current look at default settings.
- Preserve AES-256-GCM at rest, the Keystore key lifecycle, the recovery-code flow and HTTPS-only base URLs.
- Do not add dependencies outside the spec's candidate set. Do not add `freezed`, `get_it`, `go_router`, or a second HTTP stack.
- No release build, no signing change, no push. Commits are local.
- Do not touch `server/`, `store/`, `android/`, `ios/`, `macos/`, `linux/`, `windows/` or `web/` except where a task explicitly says so.
- New l10n keys are additive and must exist in both `lib/l10n/app_en.arb` and `lib/l10n/app_ar.arb`.
- Gate commands after every task: `dart format --output=none --set-exit-if-changed lib test`, `flutter analyze --no-pub`, `flutter test --no-pub <changed tests>`. Full suite before a phase commit.
- Baseline test count at `89c53d8`: **949 passed**. No test may be deleted, skipped or weakened; the count may only grow.
- Generated Drift files are committed. CI fails when `build_runner` produces a diff.
- `flutter test` runs on Ubuntu CI and on Windows locally. On Windows the SQLite test bootstrap opens `winsqlite3.dll`; on CI it opens the system `libsqlite3`.

## Review Focus

The five conditions most likely to bite a real personal user, and the task that pins each:

1. **Corrupt/undecryptable legacy thread during migration** — other threads must still migrate, no old key may be deleted, and the migration must report a retryable failure. Pinned in Task 19.
2. **429 with a malformed or past `Retry-After`** — the client must fall back to bounded exponential backoff and never spin on a zero/negative delay. Pinned in Task 8.
3. **SSE JSON frame split across chunk boundaries** — no delta may be dropped or duplicated when a `data:` line arrives in pieces. Pinned in Task 7.
4. **Newest user message alone exceeds the context budget** — it is sent intact, never silently dropped or truncated; the trim notice reports the dropped older turns. Pinned in Task 6.
5. **Disk/write failure during `appendMessage`** — the repository returns a typed failure, `message_count` is unchanged, and existing messages remain readable. Pinned in Task 17.

## Task 1: Drift schema, database and test bootstrap

**Files:**
- Create: `lib/core/storage/data/database/tables.dart`
- Create: `lib/core/storage/data/database/app_database.dart`
- Create (generated): `lib/core/storage/data/database/app_database.g.dart`
- Create: `test/support/sqlite_test_bootstrap.dart`
- Create: `test/storage/app_database_test.dart`
- Modify: `pubspec.yaml`

**Interfaces:**
- Produces: `class AppDatabase extends _$AppDatabase` with `AppDatabase(QueryExecutor e)`, `schemaVersion => 1`, tables `conversations`, `messages`, `attachments`, `settingsEntries`, `metaEntries`, `legacyBackups`.
- Produces: `void configureSqliteForTests()` — no-op on non-Windows, `open.overrideFor` with `winsqlite3.dll` on Windows.
- Produces companions: `ConversationsCompanion`, `MessagesCompanion`, `AttachmentsCompanion`.

- [ ] **Step 1: Add the dependencies**

Run:
```bash
flutter pub add drift drift_flutter sqlite3_flutter_libs
flutter pub add --dev drift_dev build_runner sqlite3
```
Expected: `pubspec.yaml`/`pubspec.lock` updated; no version conflicts.

- [ ] **Step 2: Write the failing database test**

Create `test/storage/app_database_test.dart`:
```dart
import 'package:chat_ai_app/core/storage/data/database/app_database.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/sqlite_test_bootstrap.dart';

void main() {
  setUpAll(configureSqliteForTests);

  test('schema v1 stores and reads a conversation row', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    await db.into(db.conversations).insert(
      ConversationsCompanion.insert(
        id: 'c1',
        titleCipher: 'cipher',
        createdAt: 1,
        updatedAt: 2,
      ),
    );

    final row = await db.select(db.conversations).getSingle();
    expect(row.id, 'c1');
    expect(row.messageCount, 0);
  });

  test('foreign keys cascade from a conversation to its messages', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await db.into(db.conversations).insert(
      ConversationsCompanion.insert(
        id: 'c1',
        titleCipher: 'cipher',
        createdAt: 1,
        updatedAt: 2,
      ),
    );
    await db.into(db.messages).insert(
      MessagesCompanion.insert(
        id: 'm1',
        conversationId: 'c1',
        seq: 1,
        role: 'user',
        textCipher: 'cipher',
        createdAt: 3,
      ),
    );
    await (db.delete(db.conversations)..where((t) => t.id.equals('c1'))).go();
    expect(await db.select(db.messages).get(), isEmpty);
  });
}
```

- [ ] **Step 3: Run the test and confirm it fails**

Run: `flutter test --no-pub test/storage/app_database_test.dart`
Expected: FAIL to compile — `app_database.dart` and `sqlite_test_bootstrap.dart` do not exist.

- [ ] **Step 4: Write the tables**

Create `lib/core/storage/data/database/tables.dart` with Drift table classes exactly matching the spec §5.1:
`Conversations` (id TEXT PK, titleCipher, createdAt, updatedAt, messageCount default 0, modelId nullable, systemCipher nullable, schemaVersion default 1), `Messages` (id TEXT PK, conversationId references conversations on delete cascade, seq, role, textCipher, reasoningCipher nullable, errorCode nullable, finishReason nullable, promptTokens nullable, completionTokens nullable, truncated bool default false, createdAt, unique `(conversationId, seq)`), `Attachments` (spec §5.1 columns), `SettingsEntries` (`key` TEXT PK, `value`), `MetaEntries` (`key` TEXT PK, `value`), `LegacyBackups` (`id` TEXT PK, `payload`, `createdAt`).

- [ ] **Step 5: Write the database class and bootstrap**

`AppDatabase` uses `@DriftDatabase(tables: [...])`, `schemaVersion => 1`, `MigrationStrategy(onCreate: (m) => m.createAll(), beforeOpen: (details) async { await customStatement('PRAGMA foreign_keys = ON'); })`.
`configureSqliteForTests()` uses `dart:ffi` + `package:sqlite3/open.dart`:
```dart
void configureSqliteForTests() {
  if (!Platform.isWindows) return;
  open.overrideFor(OperatingSystem.windows, () => DynamicLibrary.open('winsqlite3.dll'));
}
```

- [ ] **Step 6: Generate the Drift code**

Run: `dart run build_runner build --delete-conflicting-outputs`
Expected: `app_database.g.dart` created; no build errors.

- [ ] **Step 7: Run the tests and confirm they pass**

Run: `flutter test --no-pub test/storage/app_database_test.dart`
Expected: PASS (2 tests).

- [ ] **Step 8: Commit**

```bash
git add pubspec.yaml pubspec.lock lib/core/storage/data/database test/storage/app_database_test.dart test/support/sqlite_test_bootstrap.dart
git commit -m "feat(storage): add the Drift schema and database"
```

## Task 2: CoreFlags and the selection seam

**Files:**
- Create: `lib/app/di/core_flags.dart`
- Modify: `lib/app/di/app_overrides.dart`
- Create: `test/app/di/core_flags_test.dart`

**Interfaces:**
- Produces: `class CoreFlags { const CoreFlags({this.useNewAiCore = false, this.useNewStorage = false, this.useNewInputs = false, this.useAdvancedSettings = false}); factory CoreFlags.fromEnvironment(); }`
- Produces: `final coreFlagsProvider = Provider<CoreFlags>((ref) => CoreFlags.fromEnvironment());`
- Consumes: nothing.

- [ ] **Step 1: Write the failing test**

`test/app/di/core_flags_test.dart`:
```dart
import 'package:chat_ai_app/app/di/core_flags.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('all flags default to false', () {
    const flags = CoreFlags();
    expect(flags.useNewAiCore, isFalse);
    expect(flags.useNewStorage, isFalse);
    expect(flags.useNewInputs, isFalse);
    expect(flags.useAdvancedSettings, isFalse);
  });

  test('explicit flags are preserved', () {
    const flags = CoreFlags(useNewAiCore: true, useNewStorage: true);
    expect(flags.useNewAiCore, isTrue);
    expect(flags.useNewStorage, isTrue);
  });
}
```

- [ ] **Step 2: Run it and confirm it fails**

Run: `flutter test --no-pub test/app/di/core_flags_test.dart`
Expected: FAIL — `core_flags.dart` missing.

- [ ] **Step 3: Implement the flags**

`CoreFlags.fromEnvironment()` reads `const bool.fromEnvironment('USE_NEW_AI_CORE')`, `USE_NEW_STORAGE`, `USE_NEW_INPUTS`, `USE_ADVANCED_SETTINGS`, all `defaultValue: false`.
Add `coreFlagsProvider` in the same file (it is `app/di`, allowed to import Riverpod).
Add `appOverrides()` to include `coreFlagsProvider.overrideWithValue(CoreFlags.fromEnvironment())` only if a test needs an override; production can read the provider directly.

- [ ] **Step 4: Run the test**

Run: `flutter test --no-pub test/app/di/core_flags_test.dart`
Expected: PASS (2 tests).

- [ ] **Step 5: Commit**

```bash
git add lib/app/di/core_flags.dart test/app/di/core_flags_test.dart
git commit -m "feat(app): add core rewrite flags"
```

## Task 3: Characterization tests for the old behavior

**Files:**
- Create: `test/characterization/old_ai_contract_test.dart`
- Create: `test/characterization/old_storage_contract_test.dart`

**Interfaces:**
- Consumes: `HttpErrorMapper.errorForStatus(int, String)`, `ChatHistoryWindow.build(...)`, `PrefsConversationStore`, `ConversationCipher`.
- Produces: nothing; these tests are the parity baseline.

- [ ] **Step 1: Write the old-AI characterization test**

Assert the current contract:
```dart
expect(HttpErrorMapper.errorForStatus(401, '').type, AiErrorType.unauthorized);
expect(HttpErrorMapper.errorForStatus(402, '').type, AiErrorType.invalidRequest); // current bug, pinned
expect(HttpErrorMapper.errorForStatus(429, '').type, AiErrorType.rateLimited);
expect(HttpErrorMapper.errorForStatus(500, '').type, AiErrorType.server);
```
Plus a `ChatHistoryWindow.build` fixture with 60 messages: expect at most 40 turns, <= 24,000 chars, newest kept, leading orphan assistant dropped.

- [ ] **Step 2: Write the old-storage characterization test**

Use `SharedPreferences.setMockInitialValues({})`, a `ConversationCipher` with a fixed 32-byte key, `PrefsConversationStore`:
- save two threads, load all, expect newest-first order and exact message text;
- save the active id and read it back;
- clear and expect empty.
This pins the old round-trip before the Drift store exists.

- [ ] **Step 3: Run both tests**

Run: `flutter test --no-pub test/characterization`
Expected: PASS against the current code.

- [ ] **Step 4: Commit**

```bash
git add test/characterization
git commit -m "test(characterization): pin the old ai and storage contracts"
```

## Task 4: CI generated-code and SQLite gates

**Files:**
- Modify: `.github/workflows/ci.yml`
- Modify: `CONTRIBUTING.md`

**Interfaces:**
- Consumes: Task 1's generated file.
- Produces: a CI step that fails on generated-code drift.

- [ ] **Step 1: Add the generated-code step**

After `flutter pub get` and before `Check formatting`:
```yaml
- name: Generate Drift code
  run: dart run build_runner build --delete-conflicting-outputs
- name: Check generated code is committed
  run: git diff --exit-code
```
If `libsqlite3` is missing on `ubuntu-latest`, add `sudo apt-get update && sudo apt-get install -y libsqlite3-dev` before the test step.

- [ ] **Step 2: Document the gate and the Windows bootstrap**

Append to `CONTRIBUTING.md` gate list: `dart run build_runner build --delete-conflicting-outputs` + `git diff --exit-code`, and a one-line note that Windows tests use `winsqlite3.dll` via `test/support/sqlite_test_bootstrap.dart`.

- [ ] **Step 3: Verify locally**

Run:
```bash
dart run build_runner build --delete-conflicting-outputs
git diff --exit-code
flutter test --no-pub test/storage/app_database_test.dart
```
Expected: no diff, tests pass.

- [ ] **Step 4: Commit**

```bash
git add .github/workflows/ci.yml CONTRIBUTING.md
git commit -m "ci: verify generated drift code and sqlite tests"
```

## Task 5: AI domain types and the `AiGateway` port

**Files:**
- Create: `lib/core/ai/domain/ai_types.dart`
- Create: `lib/core/ai/domain/ai_error.dart`
- Create: `lib/core/ai/domain/ai_gateway.dart`
- Create: `test/core/ai/domain/ai_types_test.dart`

**Interfaces:**
- Produces:
```dart
enum AiRole { system, user, assistant }
sealed class AiPart { const AiPart(); }
final class TextPart extends AiPart { const TextPart(this.text); final String text; }
final class ImagePart extends AiPart { const ImagePart({required this.bytes, required this.mime}); final Uint8List bytes; final String mime; }
final class AiMessage { const AiMessage({required this.role, required this.parts}); final AiRole role; final List<AiPart> parts; }
final class AiOptions { const AiOptions({this.maxTokens, this.temperature, this.topP, this.seed, this.stop}); ... }
final class AiRequest { const AiRequest({required this.modelId, required this.messages, this.options = const AiOptions(), this.stream = true}); ... }
sealed class AiEvent { const AiEvent(); }
final class AiDelta extends AiEvent { const AiDelta({this.content = '', this.reasoning = ''}); ... }
final class AiUsage extends AiEvent { const AiUsage({this.promptTokens, this.completionTokens}); ... }
final class AiFinished extends AiEvent { const AiFinished({this.finishReason, this.truncated = false}); ... }
enum AiNoticeKind { retrying, contextTrimmed, length, contentFilter, parseError, partialPreserved }
final class AiNotice extends AiEvent { const AiNotice(this.kind, {this.detail}); ... }
final class AiFailure extends AiEvent { const AiFailure(this.error); final AiError error; }
```
- Produces in `ai_error.dart`:
```dart
enum AiErrorKind { notConfigured, network, timeout, unauthorized, rateLimited, outOfCredits, invalidRequest, contextLength, contentFilter, server, canceled, unknown }
final class AiError { const AiError(this.kind, {this.message = '', this.statusCode, this.providerCode, this.retryAfter, this.requestId}); ... }
```
- Produces in `ai_gateway.dart`:
```dart
abstract interface class AiGateway {
  Future<List<AiModel>> listModels();
  Future<AiReply> complete(AiRequest request);
  Stream<AiEvent> stream(AiRequest request);
  void dispose();
}
```
`AiGateway` is the new port; the old `AiService` stays until Phase 5.

- [ ] **Step 1: Write the failing type test**

Assert: a `TextPart` and `ImagePart` survive an `AiMessage`; `AiRequest` defaults `stream: true`; `AiError.toString()` does not include the API key (pass a dummy key in the message and assert `contains` is false); `AiFailure` carries the typed kind.

- [ ] **Step 2: Run it and confirm it fails**

Run: `flutter test --no-pub test/core/ai/domain/ai_types_test.dart`
Expected: FAIL — missing files.

- [ ] **Step 3: Implement the types**

Plain immutable classes with `==`/`hashCode` on value fields. `AiError.toString()` prints only `kind` and sanitized message; never print headers or keys.

- [ ] **Step 4: Run the test**

Run: `flutter test --no-pub test/core/ai/domain/ai_types_test.dart`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add lib/core/ai/domain/ai_types.dart lib/core/ai/domain/ai_error.dart lib/core/ai/domain/ai_gateway.dart test/core/ai/domain/ai_types_test.dart
git commit -m "feat(ai): add the new domain types and gateway port"
```

## Task 6: Token estimator and context budget

**Files:**
- Create: `lib/core/ai/domain/context_budget.dart`
- Create: `test/core/ai/domain/context_budget_test.dart`

**Interfaces:**
- Produces:
```dart
enum ContextPolicy { auto, full, custom }
final class ContextPlan {
  const ContextPlan({required this.messages, required this.droppedCount, required this.estimatedTokens, required this.newestExceedsBudget});
  final List<AiMessage> messages;
  final int droppedCount;
  final int estimatedTokens;
  final bool newestExceedsBudget;
}
int estimateTokens(Iterable<AiMessage> messages);
ContextPlan planContext({required List<AiMessage> messages, required ContextPolicy policy, required int budgetTokens});
```
Rules: the first `system` message is always kept; `full` returns everything with `droppedCount: 0`; `auto`/`custom` walk newest-first; keep the newest user/assistant message even when it alone exceeds the budget and set `newestExceedsBudget: true`; do not split a message.

- [ ] **Step 1: Write the failing tests**

Cases:
- 60 alternating messages, 100 chars each, budget 24,000 chars ≈ 7,500 tokens: drops the oldest, keeps the newest, `droppedCount > 0`.
- A single 50,000-char user message with budget 1,000: `messages.length == 1`, `newestExceedsBudget` true.
- A system prompt + 3 messages: system is always `messages.first`.
- `ContextPolicy.full`: all 60 returned, `droppedCount == 0`.
- An image message adds 1,000 tokens to the estimate.

- [ ] **Step 2: Run and confirm they fail**

Run: `flutter test --no-pub test/core/ai/domain/context_budget_test.dart`
Expected: FAIL — `context_budget.dart` missing.

- [ ] **Step 3: Implement the estimator and planner**

Estimator: `ceil(utf16Length / 3.2)` per text part, `+4` per message, `+1000` per image. Planner: preserve system; iterate from the end; stop before exceeding; never drop the newest non-system message. Keep the original order in the result.

- [ ] **Step 4: Run the tests**

Run: `flutter test --no-pub test/core/ai/domain/context_budget_test.dart`
Expected: PASS (5 tests).

- [ ] **Step 5: Commit**

```bash
git add lib/core/ai/domain/context_budget.dart test/core/ai/domain/context_budget_test.dart
git commit -m "feat(ai): add token estimation and context budgeting"
```

## Task 7: SSE frame parser

**Files:**
- Create: `lib/core/ai/data/river/sse_parser.dart`
- Create: `test/core/ai/data/river/sse_parser_test.dart`

**Interfaces:**
- Produces:
```dart
sealed class SseFrame { const SseFrame(); }
final class SseData extends SseFrame { const SseData(this.data); final String data; }
final class SseComment extends SseFrame { const SseComment(this.text); final String text; }
final class SseDone extends SseFrame { const SseDone(); }
final class SseParser {
  SseParser({this.maxBufferChars = 4 * 1024 * 1024});
  List<SseFrame> add(String chunk);
  List<SseFrame> close();
}
```
The parser handles `\n` and `\r\n`, multi-line `data:` payloads joined with `\n`, comments, `event:`/`id:`/`retry:` ignored, and `[DONE]` → `SseDone`.

- [ ] **Step 1: Write the failing tests**

Cases:
- `add('data: {"a":1}\n\n')` → one `SseData('{"a":1}')`.
- A JSON payload split as `'data: {"a"'` then `':1}\n\n'` → one `SseData('{"a":1}')` (Review Focus 3).
- `data: line1\ndata: line2\n\n` → `SseData('line1\nline2')`.
- `: keep-alive\n\n` → `SseComment`.
- `data: [DONE]\n\n` → `SseDone`.
- A partial frame on `close()` without a trailing blank line is flushed.
- A buffer over `maxBufferChars` throws `FormatException`.

- [ ] **Step 2: Run and confirm failure**

Run: `flutter test --no-pub test/core/ai/data/river/sse_parser_test.dart`
Expected: FAIL — missing file.

- [ ] **Step 3: Implement the parser**

Keep a `StringBuffer` of the current frame; on each `add`, split on `\n`, trim `\r`, process lines, and emit on a blank line. `close()` flushes a non-empty pending frame.

- [ ] **Step 4: Run the tests**

Run: `flutter test --no-pub test/core/ai/data/river/sse_parser_test.dart`
Expected: PASS (7 tests).

- [ ] **Step 5: Commit**

```bash
git add lib/core/ai/data/river/sse_parser.dart test/core/ai/data/river/sse_parser_test.dart
git commit -m "feat(ai): add the streaming SSE frame parser"
```

## Task 8: Retry policy

**Files:**
- Create: `lib/core/ai/data/river/retry_policy.dart`
- Create: `test/core/ai/data/river/retry_policy_test.dart`

**Interfaces:**
- Produces:
```dart
final class RetryPolicy {
  const RetryPolicy({this.maxAttempts = 3, this.baseDelay = const Duration(seconds: 1), this.maxDelay = const Duration(seconds: 30), this.jitter = 0.2, this.random});
  final int maxAttempts;
  final Duration baseDelay;
  final Duration maxDelay;
  final double jitter;
  bool shouldRetry(AiErrorKind kind);
  Duration delayFor({required int attempt, Duration? retryAfter});
}
```
`attempt` is 1-based. Retry only on `network`, `timeout`, `rateLimited`, `server`. Honor `retryAfter` when it is positive and <= `maxDelay`; otherwise use `baseDelay * 2^(attempt-1)` with ±`jitter`.

- [ ] **Step 1: Write the failing tests**

Cases:
- `shouldRetry` true for network/timeout/rateLimited/server; false for unauthorized/outOfCredits/invalidRequest/contextLength/canceled.
- `delayFor(attempt: 1)` within `800ms..1200ms` with jitter; use a seeded `Random`.
- `delayFor(attempt: 3)` within `3.2s..4.8s`.
- `retryAfter: Duration(seconds: 5)` → 5s.
- `retryAfter: Duration.zero` or negative → backoff, not zero (Review Focus 2).
- `retryAfter: Duration(hours: 1)` → clamped to `maxDelay`.
- `attempt > maxAttempts` → `Duration.zero` and caller must stop (documented; the test asserts `shouldRetry` is not consulted).

- [ ] **Step 2: Run and confirm failure**

Run: `flutter test --no-pub test/core/ai/data/river/retry_policy_test.dart`
Expected: FAIL — missing file.

- [ ] **Step 3: Implement the policy**

Use `Duration(microseconds: ...)` arithmetic; clamp negative/zero to the backoff. `random` defaults to `Random()`.

- [ ] **Step 4: Run the tests**

Run: `flutter test --no-pub test/core/ai/data/river/retry_policy_test.dart`
Expected: PASS (7 tests).

- [ ] **Step 5: Commit**

```bash
git add lib/core/ai/data/river/retry_policy.dart test/core/ai/data/river/retry_policy_test.dart
git commit -m "feat(ai): add retry policy with Retry-After handling"
```

## Task 9: HTTP and stream error mapper

**Files:**
- Create: `lib/core/ai/data/river/river_error_mapper.dart`
- Create: `test/core/ai/data/river/river_error_mapper_test.dart`

**Interfaces:**
- Produces:
```dart
AiError mapHttpError({required int status, required String body, Map<String, String> headers = const {}});
AiError mapStreamError({required String code, required String message});
AiError mapTransportError(Object error);
```
Mapping per spec §6.5. `mapHttpError` parses `Retry-After` in seconds or HTTP-date; `mapStreamError` recognizes `context_length_exceeded`, `insufficient_quota`, `content_filter`.

- [ ] **Step 1: Write the failing table test**

Assert:
- 401/403 → unauthorized; 402 → outOfCredits; 404 → invalidRequest; 408 → timeout; 429 → rateLimited with `retryAfter`; 500 → server.
- `{"error":{"code":"context_length_exceeded"}}` on 400 → contextLength.
- `{"error":{"code":"insufficient_quota"}}` on 429 → outOfCredits (not rateLimited).
- `finish_reason: content_filter` in a stream error → contentFilter.
- `Retry-After: 2` → 2s; `Retry-After: not-a-date` → null; an HTTP-date in the past → null.
- A 9 KB body is capped; the returned message is <= 500 chars.

- [ ] **Step 2: Run and confirm failure**

Run: `flutter test --no-pub test/core/ai/data/river/river_error_mapper_test.dart`
Expected: FAIL — missing file.

- [ ] **Step 3: Implement the mapper**

Reuse `HttpErrorMapper.sanitizeMessage` and `maxErrorBodyBytes` (import the existing class) so sanitization stays identical. Do not log bodies or headers.

- [ ] **Step 4: Run the tests**

Run: `flutter test --no-pub test/core/ai/data/river/river_error_mapper_test.dart`
Expected: PASS (8 tests).

- [ ] **Step 5: Commit**

```bash
git add lib/core/ai/data/river/river_error_mapper.dart test/core/ai/data/river/river_error_mapper_test.dart
git commit -m "feat(ai): add the typed error mapper"
```

## Task 10: Request mapper, model list and non-streaming completion

**Files:**
- Create: `lib/core/ai/data/river/river_request_mapper.dart`
- Create: `lib/core/ai/data/river/river_engine.dart`
- Create: `test/core/ai/data/river/river_engine_complete_test.dart`

**Interfaces:**
- Produces:
```dart
final class RiverEngine implements AiGateway {
  RiverEngine({required ApiConfig config, http.Client? client, RetryPolicy? retryPolicy, Duration? requestTimeout});
  Future<List<AiModel>> listModels();
  Future<AiReply> complete(AiRequest request);
  Stream<AiEvent> stream(AiRequest request); // Task 11
  void dispose();
}
```
`river_request_mapper.dart` produces the JSON body:
`model`, `messages`, `stream`, optional `max_tokens`, `temperature`, `top_p`, `seed`, `stop`; text parts become `{"type":"text","text":...}`; image parts become `{"type":"image_url","image_url":{"url":"data:<mime>;base64,..."}}`; system role is `system`.

- [ ] **Step 1: Write the failing tests**

Use `http.MockClient`:
- `GET /models` with `{"data":[{"id":"a"},{"id":"a"},{"id":"b"}]}` → two models, deduped.
- `POST /chat/completions` returns `{"choices":[{"message":{"content":"hi","reasoning_content":"why"},"finish_reason":"stop"}],"usage":{"prompt_tokens":3,"completion_tokens":2}}` → `AiReply(content: 'hi', reasoning: 'why', finishReason: 'stop', promptTokens: 3, completionTokens: 2)`.
- The captured request has `Authorization: Bearer test-key`, `Content-Type: application/json`, and the exact body keys above.
- A `TextPart` + `ImagePart` produce the expected content array and data URL.
- 402 returns `AiException`/`AiError` with `outOfCredits` (throw `AiException` is not used by the new port; return/throw a typed `AiErrorException` wrapper). Define `final class AiErrorException implements Exception { final AiError error; }` in `ai_error.dart`.
- A 400 with `context_length_exceeded` throws `AiErrorException(contextLength)`.

- [ ] **Step 2: Run and confirm failure**

Run: `flutter test --no-pub test/core/ai/data/river/river_engine_complete_test.dart`
Expected: FAIL — missing files.

- [ ] **Step 3: Implement the mapper and the non-streaming path**

Use the existing `ApiConfig` (`baseUrl`, `apiKey`) and `http.Client`. URL join: `${config.baseUrl}/models`, `${config.baseUrl}/chat/completions`. `requestTimeout` defaults to 300s; `0` disables. `complete` builds the body with `stream: false` and parses the first choice. `listModels` maps ids through `AiModel.fromId`.

- [ ] **Step 4: Run the tests**

Run: `flutter test --no-pub test/core/ai/data/river/river_engine_complete_test.dart`
Expected: PASS (6 tests).

- [ ] **Step 5: Commit**

```bash
git add lib/core/ai/data/river/river_request_mapper.dart lib/core/ai/data/river/river_engine.dart lib/core/ai/domain/ai_error.dart test/core/ai/data/river/river_engine_complete_test.dart
git commit -m "feat(ai): add the river request mapper and non-streaming completion"
```

## Task 11: Streaming, cancellation and partial preservation

**Files:**
- Modify: `lib/core/ai/data/river/river_engine.dart`
- Create: `lib/core/ai/data/river/river_stream_mapper.dart`
- Create: `test/core/ai/data/river/river_engine_stream_test.dart`

**Interfaces:**
- Produces: `Stream<AiEvent> RiverEngine.stream(AiRequest request)`; `river_stream_mapper.dart` maps `SseData` JSON to `AiDelta`, `AiUsage`, `AiFinished`, `AiNotice`, `AiFailure`.
- Consumes: Task 7 `SseParser`, Task 9 error mapper, Task 5 events.

- [ ] **Step 1: Write the failing stream tests**

Cases:
- Two `data:` frames with `content` deltas → `AiDelta('Hel')`, `AiDelta('lo')`, `AiFinished`.
- `reasoning_content` → `AiDelta(reasoning: ...)`.
- `usage` in the final frame → `AiUsage(1,2)`.
- `finish_reason: content_filter` → `AiNotice(contentFilter)` then `AiFinished`.
- A socket close without `[DONE]` → `AiFinished(truncated: true)`.
- A malformed JSON frame → `AiNotice(parseError)`, then the next valid delta still arrives.
- Cancelling the stream subscription stops the HTTP request; no further events.
- A mid-stream `AiFailure` after deltas emits the error and the accumulated text is available to the caller (the caller persists it; the engine does not duplicate).

- [ ] **Step 2: Run and confirm failure**

Run: `flutter test --no-pub test/core/ai/data/river/river_engine_stream_test.dart`
Expected: FAIL — `stream` throws `UnimplementedError`.

- [ ] **Step 3: Implement streaming**

Use `http.Request` + `client.send`; pipe `response.stream.transform(utf8.decoder)` into `SseParser`, map frames, and close the subscription on cancel. Enforce the 8 MB / 4 M char caps; exceeding emits `AiFailure(server)`.

- [ ] **Step 4: Run the tests**

Run: `flutter test --no-pub test/core/ai/data/river/river_engine_stream_test.dart`
Expected: PASS (8 tests).

- [ ] **Step 5: Commit**

```bash
git add lib/core/ai/data/river/river_engine.dart lib/core/ai/data/river/river_stream_mapper.dart test/core/ai/data/river/river_engine_stream_test.dart
git commit -m "feat(ai): add streaming, cancellation and partial events"
```

## Task 12: Retry integration in the engine

**Files:**
- Modify: `lib/core/ai/data/river/river_engine.dart`
- Create: `test/core/ai/data/river/river_engine_retry_test.dart`

**Interfaces:**
- Consumes: Task 8 `RetryPolicy`, Task 9 `mapHttpError`.
- Produces: retry behavior inside `complete` and `stream`.

- [ ] **Step 1: Write the failing retry tests**

Cases:
- A `MockClient` fails 500 twice then returns 200 → `complete` succeeds; exactly 3 calls.
- 429 with `Retry-After: 0` then 200 → succeeds; the delay is bounded by the backoff (Review Focus 2).
- 400 → exactly 1 call.
- `maxAttempts: 0` → exactly 1 call, error returned.
- Cancel during the backoff delay stops before the next call (use a `Completer` and a fake clock/delay injection).
- A stream that emits a delta then fails is not retried; the caller receives the delta + failure.

- [ ] **Step 2: Run and confirm failure**

Run: `flutter test --no-pub test/core/ai/data/river/river_engine_retry_test.dart`
Expected: FAIL — only one call / no retry.

- [ ] **Step 3: Implement retry**

Wrap `send` in a loop; on a retryable `AiError`, await `policy.delayFor` and emit `AiNotice(retrying, detail: '<attempt>/<max>')` on streams. Do not retry after the first streamed delta. A `CancelableOperation`/`StreamSubscription` cancel must abort the delay.

- [ ] **Step 4: Run the tests**

Run: `flutter test --no-pub test/core/ai/data/river/river_engine_retry_test.dart`
Expected: PASS (6 tests).

- [ ] **Step 5: Commit**

```bash
git add lib/core/ai/data/river/river_engine.dart test/core/ai/data/river/river_engine_retry_test.dart
git commit -m "feat(ai): retry transient failures with backoff"
```

## Task 13: Model catalog and capability fallback

**Files:**
- Modify: `lib/core/ai/domain/ai_model.dart`
- Create: `lib/core/ai/domain/model_catalog.dart`
- Create: `test/core/ai/domain/model_catalog_test.dart`

**Interfaces:**
- Modify `AiModel`: add `final int? contextWindowTokens;` and `final bool capabilitiesKnown;` with defaults, keeping existing constructors and constants source-compatible.
- Produces:
```dart
final class ModelCatalog {
  static AiModel merge(AiModel raw);
  static AiModel? pickVisionFallback(List<AiModel> models, {String? preferredId});
  static AiModel? pickFirst(List<AiModel> models, {String? preferredId});
}
```

- [ ] **Step 1: Write the failing tests**

Cases:
- `AiModel.fromId('deepseek-ai/DeepSeek-V4.1-Flash')` has `supportsReasoning: true`, `capabilitiesKnown: true`.
- An unknown id has `capabilitiesKnown: false`, `supportsVision: false`.
- `pickVisionFallback` returns the preferred id when it supports vision; otherwise the first vision model; otherwise null.
- `pickFirst` returns the preferred id when present; otherwise the first model.

- [ ] **Step 2: Run and confirm failure**

Run: `flutter test --no-pub test/core/ai/domain/model_catalog_test.dart`
Expected: FAIL — missing fields/class.

- [ ] **Step 3: Implement the catalog**

Extend the existing `_metadata` map with the known context windows and `capabilitiesKnown: true`. Unknown ids stay text-only.

- [ ] **Step 4: Run the tests**

Run: `flutter test --no-pub test/core/ai/domain/model_catalog_test.dart`
Expected: PASS (5 tests).

- [ ] **Step 5: Commit**

```bash
git add lib/core/ai/domain/ai_model.dart lib/core/ai/domain/model_catalog.dart test/core/ai/domain/model_catalog_test.dart
git commit -m "feat(ai): add model capabilities and vision fallback"
```

## Task 14: Wire the new AI behind the flag

**Files:**
- Modify: `lib/app/di/app_overrides.dart`
- Modify: `lib/core/ai/presentation/providers/ai_providers.dart`
- Create: `test/app/di/ai_flag_wiring_test.dart`

**Interfaces:**
- Produces: `final aiGatewayProvider = Provider<AiGateway>((ref) => throw 'aiGatewayProvider must be overridden');`
- In `appOverrides()`: when `coreFlags.useNewAiCore` is true, override `aiGatewayProvider` with `RiverEngine(config: config)`; the old `aiServiceFactoryProvider` stays for the old path.
- The existing `aiServiceProvider` remains untouched when the flag is off.

- [ ] **Step 1: Write the failing test**

Use a `ProviderContainer` with `coreFlagsProvider.overrideWithValue(const CoreFlags(useNewAiCore: true))` and a fake `ApiConfig`; assert `aiGatewayProvider` resolves to `RiverEngine`. With the flag false, assert `aiGatewayProvider` throws (no override) and `aiServiceProvider` still resolves to the old fake.

- [ ] **Step 2: Run and confirm failure**

Run: `flutter test --no-pub test/app/di/ai_flag_wiring_test.dart`
Expected: FAIL — provider missing.

- [ ] **Step 3: Implement the wiring**

Add the provider; in `appOverrides()`, read the flags at construction and return the matching override. Do not construct `RiverEngine` when the flag is off.

- [ ] **Step 4: Run the test**

Run: `flutter test --no-pub test/app/di/ai_flag_wiring_test.dart`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add lib/app/di/app_overrides.dart lib/core/ai/presentation/providers/ai_providers.dart test/app/di/ai_flag_wiring_test.dart
git commit -m "feat(ai): wire the new gateway behind the flag"
```

## Task 15: AI parity harness

**Files:**
- Create: `test/parity/ai_parity_test.dart`
- Create: `test/parity/fixtures/ai_responses.dart`

**Interfaces:**
- Consumes: old `RiverAiService` (or its HTTP mapper) and new `RiverEngine`.
- Produces: a parity report over the spec §6.5 matrix.

- [ ] **Step 1: Write the parity test**

For each fixture (200, 400 context, 401, 402, 403, 404, 429, 500, truncated SSE, content_filter), build the same `MockClient` response and assert:
- the old path's `AiErrorType`/message and the new path's `AiErrorKind` map to the same user-facing category (allow the intentional 402 and context_length improvements, marked `expectedChange`);
- the streamed deltas are identical for the 200/truncated cases;
- no request body key/header regressed (Authorization, model, messages, max_tokens, stream).

- [ ] **Step 2: Run it**

Run: `flutter test --no-pub test/parity/ai_parity_test.dart`
Expected: PASS; the report includes the intentional 402/context changes.

- [ ] **Step 3: Commit**

```bash
git add test/parity
git commit -m "test(parity): compare the old and new ai paths"
```

## Task 16: Field cipher for encrypted rows and files

**Files:**
- Create: `lib/core/storage/domain/field_cipher.dart`
- Create: `lib/core/storage/data/crypto/field_cipher_impl.dart`
- Create: `test/core/storage/data/crypto/field_cipher_test.dart`

**Interfaces:**
- Produces:
```dart
abstract interface class FieldCipher {
  String sealString(String plaintext, {required String aad});
  String? openString(String envelope, {required String aad});
  Uint8List sealBytes(Uint8List plaintext, {required String aad});
  Uint8List? openBytes(Uint8List envelope, {required String aad});
}
final class FieldCipherImpl implements FieldCipher {
  FieldCipherImpl(Uint8List key);
}
```
Envelope: 12-byte nonce + ciphertext + 16-byte tag; the string form is base64 of the bytes prefixed with `v1:`. Use the existing `ConversationCipher` key and `pointycastle` GCM directly (the existing class uses a fixed AAD and cannot accept a per-field one).

- [ ] **Step 1: Write the failing tests**

Cases:
- String round-trip with AAD `a`; `openString` with AAD `b` returns null.
- Tampering one byte returns null.
- Bytes round-trip for a 1 MB `Uint8List`.
- Empty string and empty bytes round-trip.
- A wrong key returns null.

- [ ] **Step 2: Run and confirm failure**

Run: `flutter test --no-pub test/core/storage/data/crypto/field_cipher_test.dart`
Expected: FAIL — missing files.

- [ ] **Step 3: Implement the cipher**

Use `GCMBlockCipher(AESEngine())` with `AEADParameters(KeyParameter(key), 128, nonce, utf8.encode(aad))`. Never reuse a nonce; use `Random.secure()`.

- [ ] **Step 4: Run the tests**

Run: `flutter test --no-pub test/core/storage/data/crypto/field_cipher_test.dart`
Expected: PASS (5 tests).

- [ ] **Step 5: Commit**

```bash
git add lib/core/storage/domain/field_cipher.dart lib/core/storage/data/crypto/field_cipher_impl.dart test/core/storage/data/crypto/field_cipher_test.dart
git commit -m "feat(storage): add per-field authenticated encryption"
```

## Task 17: Conversation and message repositories

**Files:**
- Create: `lib/core/storage/domain/conversation_repository.dart`
- Create: `lib/core/storage/data/repositories/conversation_mapper.dart`
- Create: `lib/core/storage/data/repositories/conversation_repository_impl.dart`
- Create: `test/core/storage/data/repositories/conversation_repository_test.dart`

**Interfaces:**
- Produces the exact contract from spec §5.3:
```dart
final class ConversationSummary { final String id; final String title; final int updatedAtMs; final int messageCount; final String? modelId; }
final class ConversationPage { final List<ConversationSummary> items; final int total; final bool hasMore; }
final class MessagePage { final List<Message> items; final bool hasMore; final int? oldestSeq; }
final class SearchHit { final String conversationId; final String title; final String snippet; }
final class StorageFailure implements Exception { final String code; final String message; }
abstract interface class ConversationRepository {
  Future<ConversationPage> loadPage({int limit = 30, int offset = 0});
  Future<Conversation?> load(String id);
  Future<MessagePage> loadMessages(String id, {int limit = 100, int offset = 0});
  Future<MessagePage> loadEarlier(String id, {required int beforeSeq, int limit = 100});
  Future<void> save(Conversation conversation);
  Future<void> appendMessage(String conversationId, Message message);
  Future<void> replaceLastAssistant(String conversationId, Message message);
  Future<void> delete(String id);
  Future<void> clear();
  Future<String?> loadActiveId();
  Future<void> saveActiveId(String? id);
  Future<List<ConversationSummary>> searchTitles(String query, {int limit = 50});
  Future<List<SearchHit>> searchMessages(String query, {int limit = 50});
}
```
- `ConversationRepositoryImpl` takes `AppDatabase`, `FieldCipher`, and a `Future<T> Function<T>(T Function())`-style isolate runner (default `compute`).

- [ ] **Step 1: Write the failing tests**

Use `NativeDatabase.memory()` + a fixed 32-byte key. Cases:
- `save` two conversations, `loadPage(limit: 1)` returns the newest with `hasMore: true`, `total: 2`.
- `appendMessage` twice → `messageCount: 2`, `loadMessages` returns both in `seq` order.
- `loadEarlier(beforeSeq: 2)` returns the first message.
- `delete` cascades to messages; `load` returns null.
- `searchTitles('alpha')` finds a decrypted title; `searchMessages('needle')` finds a message.
- **Write failure (Review Focus 5):** close the DB before `appendMessage`; expect `StorageFailure` and, after reopening the same file/in-memory fixture, the prior messages and `messageCount` are unchanged. Use a file-backed temp DB for this case.

- [ ] **Step 2: Run and confirm failure**

Run: `flutter test --no-pub test/core/storage/data/repositories/conversation_repository_test.dart`
Expected: FAIL — missing files.

- [ ] **Step 3: Implement the mapper and repository**

`conversation_mapper.dart` maps `Conversation`/`Message` ↔ Drift rows, encrypting `title`, `text`, `reasoning` with the AAD constants from spec §5.2. `appendMessage` uses a transaction: insert message, update `message_count` and `updated_at`; on any exception throw `StorageFailure('write_failed', ...)` and roll back. `loadPage` selects only the summary columns. `searchTitles`/`searchMessages` decrypt in a worker isolate via the injected runner.

- [ ] **Step 4: Run the tests**

Run: `flutter test --no-pub test/core/storage/data/repositories/conversation_repository_test.dart`
Expected: PASS (6 tests).

- [ ] **Step 5: Commit**

```bash
git add lib/core/storage/domain/conversation_repository.dart lib/core/storage/data/repositories test/core/storage/data/repositories/conversation_repository_test.dart
git commit -m "feat(storage): add the paginated encrypted conversation repository"
```

## Task 18: Settings repository

**Files:**
- Create: `lib/core/storage/domain/settings_repository.dart`
- Create: `lib/core/storage/data/repositories/settings_repository_impl.dart`
- Create: `test/core/storage/data/repositories/settings_repository_test.dart`

**Interfaces:**
- Produces:
```dart
abstract interface class SettingsRepository {
  Future<Map<String, Object?>> loadAll();
  Future<void> put(String key, Object? value);
  Future<void> putAll(Map<String, Object?> values);
  Future<void> remove(String key);
  Future<void> clear();
}
```
- `SettingsRepositoryImpl(AppDatabase db)` stores each key as JSON in `settingsEntries`.

- [ ] **Step 1: Write the failing tests**

Cases: empty load; put/read a string/int/bool/list/map; overwrite; remove; clear; invalid JSON in a row is skipped without throwing and the rest load.

- [ ] **Step 2: Run and confirm failure**

Run: `flutter test --no-pub test/core/storage/data/repositories/settings_repository_test.dart`
Expected: FAIL — missing files.

- [ ] **Step 3: Implement the repository**

Use `jsonEncode`/`jsonDecode`; catch `FormatException` per row, log via `debugLog`, and skip. No plaintext secrets are stored here (API key stays in Keystore).

- [ ] **Step 4: Run the tests**

Run: `flutter test --no-pub test/core/storage/data/repositories/settings_repository_test.dart`
Expected: PASS (6 tests).

- [ ] **Step 5: Commit**

```bash
git add lib/core/storage/domain/settings_repository.dart lib/core/storage/data/repositories/settings_repository_impl.dart test/core/storage/data/repositories/settings_repository_test.dart
git commit -m "feat(storage): add the typed settings repository"
```

## Task 19: Legacy migration from SharedPreferences

**Files:**
- Create: `lib/core/storage/domain/migration_service.dart`
- Create: `lib/core/storage/data/migration/legacy_migration_service.dart`
- Create: `test/core/storage/data/migration/legacy_migration_service_test.dart`
- Create: `test/core/storage/data/migration/fixtures.dart`

**Interfaces:**
- Produces:
```dart
enum MigrationStatus { notNeeded, success, failed }
final class MigrationResult { final MigrationStatus status; final int migrated; final int skipped; final String? error; }
abstract interface class MigrationService { Future<MigrationResult> run(); }
final class LegacyMigrationService implements MigrationService {
  LegacyMigrationService({required SharedPreferences prefs, required AppDatabase db, required ConversationCipher cipher, required FieldCipher fieldCipher});
}
```

- [ ] **Step 1: Write the failing tests**

Cases:
- Legacy `chat.conversations` array with 2 threads → both rows, active id preserved, old keys deleted after verification, `status: success`.
- Two v2 per-thread envelopes → decrypted and inserted.
- Mixed legacy + v2 with a duplicate id → the newer `updatedAtMs` wins, the old copy is skipped.
- **Corrupt record (Review Focus 1):** one thread has a tampered envelope; the other threads migrate, the corrupt one is skipped, `status: failed`, `error` names the id, and **no old key is deleted** (assert the prefs keys still exist).
- Interrupted migration (simulate a DB failure on the second batch) → the first batch remains, the second is retried on rerun, no duplicates.
- Rerun after success → `notNeeded`, no duplicate rows.

- [ ] **Step 2: Run and confirm failure**

Run: `flutter test --no-pub test/core/storage/data/migration/legacy_migration_service_test.dart`
Expected: FAIL — missing files.

- [ ] **Step 3: Implement the migration**

Follow spec §5.4 exactly: batch 50, transaction per batch, SHA-256 per thread in `metaEntries`, `legacyBackups` encrypted before deletion, delete prefs only when every thread verified, set `metaEntries['schema_migrated']='1'`, idempotent skip by hash. On failure, leave all prefs keys in place and return `failed`.

- [ ] **Step 4: Run the tests**

Run: `flutter test --no-pub test/core/storage/data/migration/legacy_migration_service_test.dart`
Expected: PASS (6 tests).

- [ ] **Step 5: Commit**

```bash
git add lib/core/storage/domain/migration_service.dart lib/core/storage/data/migration test/core/storage/data/migration
git commit -m "feat(storage): migrate legacy conversations without data loss"
```

## Task 20: Wire the storage flag and the web fallback

**Files:**
- Modify: `lib/app/di/app_overrides.dart`
- Modify: `lib/app/bootstrap/bootstrap.dart`
- Modify: `lib/app/bootstrap/bootstrap_result.dart`
- Create: `lib/core/storage/data/database/database_opener.dart` (conditional export)
- Create: `lib/core/storage/data/database/database_opener_io.dart`
- Create: `lib/core/storage/data/database/database_opener_web.dart`
- Create: `test/app/di/storage_flag_wiring_test.dart`

**Interfaces:**
- Produces: `QueryExecutor openAppDatabase()` in the IO file (`driftDatabase(name: 'chatterbox')`); the web file returns an in-memory executor or throws a typed `UnsupportedError` that `app/di` never calls (web keeps `PrefsConversationStore`). `database_opener.dart` contains `export 'database_opener_io.dart' if (dart.library.html) 'database_opener_web.dart';` so `app/di` imports one path and the web build never sees `dart:io`/Drift's native opener.
- `BootstrapResult` gains `ConversationRepository? conversationRepository`; `conversationStore` remains for the flag-off path.

- [ ] **Step 1: Write the failing test**

With `CoreFlags(useNewStorage: true)`, `conversationRepositoryProvider` resolves to `ConversationRepositoryImpl`; with the flag false, it throws (no override) and `conversationStoreProvider` still resolves to the old store.

- [ ] **Step 2: Run and confirm failure**

Run: `flutter test --no-pub test/app/di/storage_flag_wiring_test.dart`
Expected: FAIL — provider/fields missing.

- [ ] **Step 3: Implement the wiring**

`app/bootstrap` opens the DB only when `useNewStorage` is true and the platform is not web; it runs `LegacyMigrationService` before building the first snapshot. On web, force the old store. Keep the old `InitialChatSnapshot` path untouched when the flag is off.

- [ ] **Step 4: Run the test and the web build**

Run:
```bash
flutter test --no-pub test/app/di/storage_flag_wiring_test.dart
flutter build web --no-pub
```
Expected: test PASS; web build completes.

- [ ] **Step 5: Commit**

```bash
git add lib/app/di/app_overrides.dart lib/app/bootstrap lib/core/storage/data/database test/app/di/storage_flag_wiring_test.dart
git commit -m "feat(storage): wire the drift repository behind the flag"
```

## Task 21: Paginated conversation list (deferred to Phase 4)

> **Deferred 2026-11-04:** the pre-rewrite `ChatNotifier` needs the full list
> and has no paginated open/delete path. Wiring only the list would break
> open/rename/delete. Task 20's `RepositoryConversationStore` bridge keeps the
> current UI correct on Drift; the lazy page UI and message-level paging move to
> the Phase-4 controller plan. The repository already exposes `loadPage`,
> `loadMessages` and `loadEarlier` and is tested.

**Files:**
- Modify: `lib/features/chat/presentation/providers/conversation_providers.dart`
- Modify: `lib/features/chat/presentation/screens/conversations_screen.dart`
- Create: `test/features/chat/presentation/conversations_pagination_test.dart`

**Interfaces:**
- Consumes: Task 17 `ConversationRepository`.
- Produces: `conversationsPageProvider` (first page + `loadMore()`), `openConversation(id)`, `deleteConversation(id)`; the screen renders `items` and calls `loadMore` when the scroll reaches the end.

- [ ] **Step 1: Write the failing widget test**

Pump `ConversationsScreen` with a fake repository returning 30 items + `hasMore: true`; assert 30 rows, scroll to the bottom, assert `loadMore` was called and 60 rows render. Delete the active conversation and assert the next one becomes active.

- [ ] **Step 2: Run and confirm failure**

Run: `flutter test --no-pub test/features/chat/presentation/conversations_pagination_test.dart`
Expected: FAIL — provider/screen not paginated.

- [ ] **Step 3: Implement the pagination**

Use a `Notifier` with `ConversationPage` state; keep the existing widget styling. Add `ScrollController` listener with a 200 px threshold. Do not change the existing empty/error/loading visuals.

- [ ] **Step 4: Run the test**

Run: `flutter test --no-pub test/features/chat/presentation/conversations_pagination_test.dart`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add lib/features/chat/presentation/providers/conversation_providers.dart lib/features/chat/presentation/screens/conversations_screen.dart test/features/chat/presentation/conversations_pagination_test.dart
git commit -m "feat(chat): paginate the conversation list"
```

## Task 22: Phase 0–2 close-out

**Files:**
- Modify: `docs/architecture/migration-log.md`
- Modify: `README.md` (only the storage/AI sections that changed; no Phase 3 claims)

**Interfaces:**
- Consumes: every previous task.
- Produces: the phase record and the verified gate numbers.

- [ ] **Step 1: Flip the AI and storage flags on by default**

Set `CoreFlags.fromEnvironment()` defaults for `useNewAiCore` and `useNewStorage` to `true`, keep `useNewInputs`/`useAdvancedSettings` false. Run the full suite; fix regressions before proceeding. If a regression is not fixable inside this plan, revert the flag default to `false` and record the blocker; do not delete the old path.

- [ ] **Step 2: Run every gate**

Run:
```bash
dart format --output=none --set-exit-if-changed lib test
flutter analyze --no-pub
flutter test --no-pub
dart run build_runner build --delete-conflicting-outputs
git diff --exit-code
flutter build apk --debug --no-pub
flutter build web --no-pub
```
Expected: format clean, analyze 0, all tests pass (>= 949 + new tests), no generated diff, debug APK and web build succeed.

- [ ] **Step 3: Append the phase entry**

Add a row to `docs/architecture/migration-log.md` with the commit range, gate results, test count and the flags' state. Update the README's storage/AI sections: Drift is the default on Android, the web keeps the old store, and the limits table points at the new settings (Phase 4 comes later).

- [ ] **Step 4: Commit**

```bash
git add docs/architecture/migration-log.md README.md lib/app/di/core_flags.dart
git commit -m "docs: record the core rewrite phases 0-2"
```

## Plan self-review

- **Spec coverage:** Phase 0 (Tasks 1–4), Phase 1 (Tasks 5–15), Phase 2 (Tasks 16–21), close-out (Task 22). Inputs (spec §7) and Advanced settings/state (spec §8–9) are explicitly deferred to separate plans, matching spec §10/§16.
- **Step scan:** Every task has a failing test, a run, an implementation, a pass run and a commit. No "TBD" or "handle edge cases"; the exact values are in the assertions.
- **Type consistency:** `AiGateway`, `AiRequest`, `AiEvent`, `AiErrorKind`, `ConversationRepository`, `ConversationPage`, `MessagePage`, `FieldCipher`, `MigrationResult` are defined once (Tasks 5, 6, 16, 17, 19) and reused by name. `AiErrorException` is introduced in Task 10 and used by Tasks 10–14.
- **Review Focus:** each of the five conditions has a named test in Tasks 6, 7, 8, 17 and 19.
- **Proportion:** the plan is ~700 lines for a 641-line spec and three subsystems; code blocks are signatures/assertions, not implementations.

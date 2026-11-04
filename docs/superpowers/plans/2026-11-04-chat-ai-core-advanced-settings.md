# Chat AI Core Wiring + Advanced Settings — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make the chat screen consume the new `AiGateway` (context budget, retry, timeout, sampling) and expose every remaining cap in an Advanced settings screen, so the user-facing limits are gone or configurable.

**Architecture:** Add a typed `AdvancedSettings` aggregate on top of the existing `SettingsRepository`; keep the pre-rewrite `AiService` path behind `useNewAiCore` for rollback. `ChatNotifier` chooses the gateway path, builds `AiRequest` through `ContextBudget`, and maps `AiEvent` into the existing chat transcript. `ChatTurnRunner` gains a gateway method; the old `run` stays. The UI keeps its design; only a notice banner and one Settings tile are added.

**Tech Stack:** Flutter 3.47.5 / Dart 3.13.4, Riverpod 2.6, existing `AiGateway`/`RiverEngine`, existing Drift `SettingsRepository` with a prefs fallback, existing l10n.

**Spec:** `docs/superpowers/specs/2026-11-04-core-rewrite-design.md`

## Global Constraints

- Flags: `useNewAiCore` is already true by default on native. The old path must stay functional when the flag is false.
- No UI redesign. The chat, composer, settings rhythm and l10n style stay.
- Android-first. Web must keep compiling; web uses the prefs settings fallback and the old AI path.
- Do not delete the old `AiService`, `ChatHistoryWindow` or `MaxTokensNotifier` in this plan; Phase 5 removes them.
- Preserve the existing one-write-per-answer persistence rule; streamed deltas never touch disk.
- Every task ends with `dart format`, `flutter analyze --no-pub`, the task tests, and a commit. No push.
- Baseline at plan start: **1131 tests passed**, format clean 260 files, analyze 0. No test may be deleted or weakened.
- New l10n keys go into both `lib/l10n/app_en.arb` and `lib/l10n/app_ar.arb`, then `flutter gen-l10n`.

## Review Focus

1. **Trim notice** — when the context budget drops older turns, the next request must still be correct and the user must see a one-line notice, never a silent cut. Pinned in Task 6.
2. **Content filter** — a filtered answer must keep its partial text and be labelled, not look complete. Pinned in Task 5/7.
3. **One write per answer** — switching to the gateway must not persist per delta. Pinned in Task 7.
4. **Legacy fallback** — with `useNewAiCore: false`, the old 40/24k path still works and its tests stay green. Pinned in Task 7.
5. **Advanced values round-trip** — a saved timeout/retry/token/context value survives a provider rebuild and an app restart. Pinned in Task 3.

## Task 1: `AdvancedSettings` model

**Files:**
- Create: `lib/core/ai/domain/advanced_settings.dart`
- Create: `test/core/ai/domain/advanced_settings_test.dart`

**Interfaces:**
```dart
final class AdvancedSettings {
  const AdvancedSettings({
    this.contextPolicy = ContextPolicy.auto,
    this.contextBudgetTokens = 100000,
    this.maxTokens = 4096,
    this.temperature,
    this.topP,
    this.seed,
    this.stop = const <String>[],
    this.requestTimeoutSeconds = 300,
    this.retryAttempts = 3,
    this.maxInputChars = 1000000,
    this.systemPromptMaxChars = 200000,
    this.showTrimNotice = true,
  });
  static const AdvancedSettings defaults = AdvancedSettings();
  AdvancedSettings copyWith({...});
  Map<String, Object?> toJson();
  factory AdvancedSettings.fromJson(Map<String, Object?> json);
  AdvancedSettings validated();
}
```
`validated()` clamps: context budget 4,000–1,000,000; maxTokens 1–131,072; temperature null or 0–2; topP null or 0–1; timeout 0 or 30–1,800; retries 0–5; maxInputChars 8,000–2,000,000; systemPromptMaxChars 4,000–500,000; stop at most 4 entries, each trimmed and non-empty.

- [ ] Write tests for defaults, JSON round-trip, every clamp boundary and an invalid type.
- [ ] Run `flutter test --no-pub test/core/ai/domain/advanced_settings_test.dart` → FAIL.
- [ ] Implement the model.
- [ ] Run the test → PASS.
- [ ] Commit `feat(ai): add the advanced settings model`.

## Task 2: Settings repository wiring

**Files:**
- Create: `lib/core/storage/data/repositories/prefs_settings_repository.dart`
- Create: `lib/core/storage/presentation/providers/settings_repository_provider.dart`
- Modify: `lib/app/bootstrap/bootstrap.dart`
- Modify: `lib/app/bootstrap/bootstrap_result.dart`
- Create: `test/app/di/settings_repository_wiring_test.dart`

**Interfaces:**
- `final settingsRepositoryProvider = Provider<SettingsRepository>((ref) => throw ...)`.
- `PrefsSettingsRepository(SharedPreferences prefs)` stores `settings.<key>` JSON strings.
- `BootstrapResult` gains `final SettingsRepository settingsRepository;` and overrides the provider.
- `bootstrapApp` creates `SettingsRepositoryImpl(database)` when Drift is active, else `PrefsSettingsRepository(preferences)`.

- [ ] Write the wiring test: boot result overrides the provider; prefs fallback round-trips a key.
- [ ] Run it → FAIL.
- [ ] Implement the prefs adapter, provider, boot fields.
- [ ] Run the test → PASS.
- [ ] Commit `feat(storage): wire the settings repository`.

## Task 3: `AdvancedSettingsNotifier`

**Files:**
- Create: `lib/core/ai/presentation/providers/advanced_settings_provider.dart`
- Create: `test/core/ai/presentation/providers/advanced_settings_provider_test.dart`

**Interfaces:**
```dart
class AdvancedSettingsNotifier extends AsyncNotifier<AdvancedSettings> {
  static const String storageKey = 'advanced_settings';
  @override Future<AdvancedSettings> build();
  Future<bool> save(AdvancedSettings value);
  Future<void> reset();
}
final advancedSettingsProvider =
    AsyncNotifierProvider<AdvancedSettingsNotifier, AdvancedSettings>(
      AdvancedSettingsNotifier.new,
    );
```
`build` reads the JSON map, falls back to defaults on absent/invalid, and never throws. `save` writes and sets `AsyncData`; a failed write leaves the old state and returns false.

- [ ] Write tests: empty repo → defaults; save/reload → values; invalid JSON → defaults; failed write → false and unchanged.
- [ ] Run → FAIL.
- [ ] Implement.
- [ ] Run → PASS.
- [ ] Commit `feat(ai): add the advanced settings notifier`.

## Task 4: Chat error codes and mapping

**Files:**
- Modify: `lib/features/chat/domain/entities/message.dart`
- Modify: `lib/features/chat/presentation/providers/streaming_answer.dart`
- Modify: `lib/features/chat/presentation/widgets/message_bubble.dart`
- Modify: `lib/l10n/app_en.arb`, `lib/l10n/app_ar.arb`
- Create: `test/features/chat/domain/chat_error_mapping_test.dart`

**Interfaces:**
- Add `ChatErrorCode.outOfCredits`, `timeout`, `contextLength`, `contentFilter`.
- Add `extension AiErrorKindChatCode on AiErrorKind { ChatErrorCode get asChatErrorCode; }` (keep the old `AiErrorType` extension).
- `message_bubble` maps the new codes to `l10n.errorOutOfCredits`, `errorTimeout`, `errorContextLength`, `errorContentFilter`.

- [ ] Write the mapping test for all `AiErrorKind` values and the new l10n keys existing in both ARBs.
- [ ] Run → FAIL.
- [ ] Implement codes, extension, widget switch, ARB entries.
- [ ] Run `flutter gen-l10n` then the test → PASS.
- [ ] Commit `feat(chat): map the new ai errors`.

## Task 5: `ChatNotice` and the trim/filter banner

**Files:**
- Create: `lib/features/chat/domain/entities/chat_notice.dart`
- Modify: `lib/features/chat/domain/entities/chat_state.dart`
- Create: `lib/features/chat/presentation/widgets/chat_notice_banner.dart`
- Modify: `lib/features/chat/presentation/screens/home_screen.dart`
- Modify: `lib/features/chat/presentation/providers/chat_provider.dart`
- Modify: `lib/l10n/app_en.arb`, `lib/l10n/app_ar.arb`
- Create: `test/features/chat/presentation/widgets/chat_notice_banner_test.dart`

**Interfaces:**
```dart
enum ChatNoticeKind { contextTrimmed, contentFilter, retrying }
final class ChatNotice {
  const ChatNotice(this.kind, {this.droppedCount = 0, this.detail});
  final ChatNoticeKind kind;
  final int droppedCount;
  final String? detail;
}
```
`ChatState` gains `final ChatNotice? notice;` and `copyWith(notice, clearNotice)`. `ChatNotifier.dismissNotice()` clears it. `ChatNoticeBanner` watches the notice and renders a one-line `Material` banner with a close button; it is inserted above the composer. l10n keys: `chatContextTrimmed(count)`, `chatContentFiltered`, `chatRetrying`.

- [ ] Write widget tests: each notice renders its copy; close clears it; null renders nothing.
- [ ] Run → FAIL.
- [ ] Implement.
- [ ] Run → PASS.
- [ ] Commit `feat(chat): show context and filter notices`.

## Task 6: Gateway stream in `ChatTurnRunner`

**Files:**
- Modify: `lib/features/chat/presentation/providers/streaming_answer.dart`
- Modify: `lib/features/chat/presentation/providers/chat_turn_runner.dart`
- Create: `test/features/chat/presentation/providers/chat_turn_runner_gateway_test.dart`

**Interfaces:**
- `StreamCapture` gains `AiError? gatewayError`, `AiNoticeKind? notice`, and `void consumeGateway(AiEvent event)`.
- `ChatTurnAnswer` gains `final ChatNotice? notice`.
- `ChatTurnRunner.runGateway(Stream<AiEvent> Function() open, {required String conversationId, required int requestId, required bool Function() abandoned, required StreamingAnswerNotifier streaming, required void Function() clearStreaming})`.
- Mapping: `AiFailure` → `ChatTurnFailure(code: error.kind.asChatErrorCode, message: error.safeMessage)`; `AiFinished`/`AiNotice(contentFilter)` → answer with notice; empty content + `length` + reasoning → `reasoningBudget`; close without terminal → truncated.

- [ ] Write tests for deltas, reasoning, content_filter, truncated, empty-length-with-reasoning, and cancel.
- [ ] Run → FAIL.
- [ ] Implement.
- [ ] Run → PASS.
- [ ] Commit `feat(chat): run the gateway stream`.

## Task 7: Wire `ChatNotifier._request` to the gateway

**Files:**
- Modify: `lib/features/chat/presentation/providers/chat_provider.dart`
- Create: `test/features/chat/presentation/providers/chat_gateway_request_test.dart`

**Interfaces:**
- `_request` reads `coreFlagsProvider`; when true, awaits `advancedSettingsProvider.future`, builds `AiRequest`:
  - system prompt as a leading `system` message,
  - every non-error transcript message as `AiMessage` with `TextPart`,
  - `planContext(...)` with the settings policy/budget,
  - `AiOptions(maxTokens, temperature, topP, seed, stop)`.
- Uses `runGateway`; on `plan.droppedCount > 0 && settings.showTrimNotice` sets `ChatNotice(contextTrimmed, droppedCount)`.
- Persists exactly once at the terminal outcome.
- The flag-off branch keeps the current `AiService` call byte-for-byte.

- [ ] Write tests with a fake `AiGateway`: request messages/options, trim notice, one persistence write per answer, flag-off still calls the old fake service.
- [ ] Run → FAIL.
- [ ] Implement.
- [ ] Run → PASS.
- [ ] Commit `feat(chat): send turns through the ai gateway`.

## Task 8: Lift the input and system-prompt caps

**Files:**
- Modify: `lib/features/chat/presentation/widgets/composer.dart`
- Modify: `lib/features/chat/presentation/providers/chat_provider.dart`
- Modify: `lib/core/ai/presentation/providers/system_prompt_provider.dart`
- Modify: `test/features/chat/presentation/widgets/composer_test.dart` (or the existing composer test)
- Modify: `test/core/ai/presentation/providers/system_prompt_provider_test.dart`

**Interfaces:**
- `Composer` reads `advancedSettingsProvider.value?.maxInputChars ?? kMaxMessageChars` and passes it to the field; `TextField.maxLength` uses it.
- `ChatNotifier.send`/`editLastUserTurn` check the same value.
- `SystemPromptNotifier` uses `advancedSettingsProvider.value?.systemPromptMaxChars ?? 4000` for its clamp and the Settings field maxLength.
- Keep `8000`/`4000` as fallbacks for tests and flag-off.

- [ ] Write tests: 100,000-char input accepted when configured; 8,000 rejected over the configured cap; system prompt 10,000 accepted when configured; default still 4,000.
- [ ] Run → FAIL.
- [ ] Implement.
- [ ] Run → PASS.
- [ ] Commit `feat(chat): lift the message and prompt caps`.

## Task 9: Advanced settings screen and Settings tile

**Files:**
- Create: `lib/features/settings/presentation/screens/advanced_settings_screen.dart`
- Create: `lib/features/settings/presentation/widgets/advanced_settings_tile.dart`
- Modify: `lib/app/app.dart`
- Modify: `lib/l10n/app_en.arb`, `lib/l10n/app_ar.arb`
- Create: `test/features/settings/presentation/screens/advanced_settings_screen_test.dart`

**Interfaces:**
- Screen sections: Context (policy dropdown, budget), Generation (max tokens, temperature, topP, seed, stop), Network (timeout, retries), Input (max input chars, system prompt max), Display (trim notice toggle), Reset.
- Save validates through `AdvancedSettings.validated()`; reset writes defaults.
- `AdvancedSettingsTile` is a `ListTile` that pushes the screen; add it to `SettingsScreen.extraTiles` in `app.dart`.

- [ ] Write widget tests: defaults render; save persists; invalid numeric input shows an inline error; reset restores defaults; tile opens the screen.
- [ ] Run → FAIL.
- [ ] Implement screen/tile/l10n.
- [ ] Run → PASS.
- [ ] Commit `feat(settings): add the advanced settings screen`.

## Task 10: Wire timeout/retry into the gateway and close out

**Files:**
- Modify: `lib/app/di/app_overrides.dart`
- Modify: `test/app/di/ai_flag_wiring_test.dart`
- Modify: `README.md`, `CONTRIBUTING.md`, `docs/architecture/migration-log.md`

**Interfaces:**
- `aiGatewayProvider` watches `advancedSettingsProvider` and constructs `RiverEngine` with `RetryPolicy(maxAttempts: settings.retryAttempts, baseDelay: 1s, maxDelay: 30s)` and `requestTimeout: Duration(seconds: settings.requestTimeoutSeconds)`.
- `RiverEngine` exposes `Duration get requestTimeout` and `RetryPolicy get retryPolicy` for the test (or the test uses a scripted timeout).

- [ ] Write a test that a saved timeout/retry setting reaches the constructed engine (via public getters).
- [ ] Run → FAIL.
- [ ] Implement and update docs (limits now configurable; old path remains flag-off).
- [ ] Run the full gates: format, analyze, full test, build_runner, debug APK, web.
- [ ] Commit `feat(ai): apply advanced network settings` and `docs: record phase 4`.

## Plan self-review

- Spec coverage: §8 settings fields, §6 AI options/context/retry, §9 streaming/notice. Input pipeline (§7) stays for Plan 3. Pagination (§5.3) stays for a later plan.
- Type consistency: `AdvancedSettings`, `ChatNotice`, `AiErrorKindChatCode`, `runGateway` are defined once and reused.
- Review Focus: tasks 3, 5, 6, 7 cover the five conditions.
- Proportion: tasks prescribe signatures and assertions, not bodies.

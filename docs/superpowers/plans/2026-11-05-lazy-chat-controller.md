# Lazy Chat Controller Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [x]`) syntax.

**Goal:** Stop loading every transcript at boot. Keep summaries plus the active thread in memory, load a thread's messages when it is opened, page older messages in, and never let a summary placeholder overwrite stored messages.

**Architecture:** `ChatNotifier` keeps the current `ChatState` shape (`List<Conversation>`), but a conversation whose messages are not loaded is a placeholder with `messages: const []`, tracked in a `_hydratedIds` set. `open(id)` hydrates on demand from `ConversationRepository.loadMessages`; persistence writes only hydrated threads. The repository gains a title-only `rename` so renaming a placeholder cannot wipe its messages. Search and export move to the repository when it is installed; the prefs/web path keeps today's full-load behavior.

**Tech Stack:** Flutter 3.47.5 / Dart 3.13.4, Riverpod 2.6, Drift, existing `ConversationRepository`.

**Spec:** `docs/superpowers/plans/2026-11-04-core-rewrite-foundation-ai-storage.md` (Task 21 + the paginated repository) and `lib/features/chat/domain/ports/conversation_repository.dart`.

## Global Constraints

- Android/Drift only; web and `USE_NEW_STORAGE=false` keep the current prefs full-load behavior.
- Every task ends green: `dart format`, `flutter analyze --no-pub`, full `flutter test --no-pub`.
- No test may be deleted unless it tests only the pre-removed full-load behavior; name every deletion in the commit.
- One persistence write per answer; do not write per streamed chunk.
- A placeholder must never be written over an existing stored thread.
- `CoreFlags.useNewStorage` stays; no new compile-time flag for this work.

## Review Focus

1. A placeholder save must not erase stored messages (worst failure: silent history loss).
2. Deleting a placeholder must delete the stored thread.
3. Renaming a placeholder must change only its title and timestamp.
4. Opening a thread while a send is in flight must not duplicate or drop turns.
5. Body search must still match messages older than the recent search window.
6. Export of an unloaded thread must load it on demand.

---

### Task 1: Title-only repository rename

**Files:**
- Modify: `lib/features/chat/domain/ports/conversation_repository.dart`
- Modify: `lib/features/chat/data/repositories/conversation_repository_impl.dart`
- Test: `test/core/storage/data/repositories/conversation_repository_test.dart`

**Interfaces:**
- Produces: `Future<void> ConversationRepository.rename(String id, String title)`.

- [x] **Step 1: Write the failing test**

Create a conversation with two messages, call `rename(id, 'New title')`, reload it, assert the title changed, `updatedAt` advanced, and both message texts are unchanged.
- [x] **Step 2: Run it → FAIL (method missing).**
- [x] **Step 3: Implement `rename`**

In the Drift repository, update only the conversation row's encrypted title and `updatedAt`; never touch the message table. Throw `StorageFailure('write_failed', …)` on failure.
- [x] **Step 4: Run the repository tests → PASS.**
- [x] **Step 5: Commit** `feat(storage): rename a conversation without rewriting its messages`

### Task 2: Search parity beyond the recent window

**Files:**
- Modify: `lib/features/chat/data/repositories/conversation_repository_impl.dart`
- Test: `test/core/storage/data/repositories/conversation_repository_test.dart`

**Interfaces:**
- Consumes: existing `searchTitles`, `searchMessages`.
- Produces: the same methods with no `_searchWindow` cap.

- [x] **Step 1: Write the failing test**

Insert one matching conversation older than `_searchWindow` (create `window + 1` summaries with the oldest matching), then assert both `searchTitles` and `searchMessages` find it.
- [x] **Step 2: Run → FAIL (capped scan misses it).**
- [x] **Step 3: Remove the window cap** and stop after `limit` hits; keep newest-first order.
- [x] **Step 4: Run the repository tests → PASS.**
- [x] **Step 5: Commit** `fix(storage): search every saved conversation`

### Task 3: Summary-first boot and lazy open

**Files:**
- Modify: `lib/features/chat/presentation/providers/initial_chat_snapshot.dart`
- Modify: `lib/features/chat/presentation/providers/chat_provider.dart`
- Modify: `lib/features/chat/presentation/providers/conversation_providers.dart` (snapshot type)
- Test: `test/features/chat/presentation/providers/chat_lazy_open_test.dart`

**Interfaces:**
- Produces: `ChatNotifier.hydratedConversationIds` (read-only `Set<String>`),
  `Future<void> ChatNotifier.open(String id)`, and placeholders with empty messages.
- Consumes: `ConversationRepository.loadMessages(id)` and `loadPage`.

- [ ] **Step 1: Write the failing test**

Seed a repository with 3 threads of 2 messages; build a container whose snapshot contains the summaries only. Assert: `state.conversations` has 3 ids, every `messages` is empty, the active id is set, and `await open('c2')` loads exactly its 2 messages while the other two stay empty.
- [ ] **Step 2: Run → FAIL (snapshot still carries messages / open is sync).**
- [ ] **Step 3: Implement the summary snapshot and lazy open**

Boot reads `loadPage` + `loadActiveId` and builds placeholders. `open` awaits `loadMessages` when the id is not hydrated, replaces that placeholder, and is a no-op when already hydrated. Keep `newConversation` and `send` hydration-aware: sending on a placeholder hydrates first. Callers may fire-and-forget `open`.
- [ ] **Step 4: Run the new test + existing chat provider/persistence tests → PASS.**
- [ ] **Step 5: Commit** `feat(chat): load a conversation's messages when it opens`

### Task 4: Persist only hydrated threads

**Files:**
- Modify: `lib/features/chat/presentation/providers/chat_provider.dart`
- Modify: `lib/features/chat/domain/services/conversation_service.dart`
- Modify: `lib/app/di/repository_conversation_store.dart`
- Test: `test/features/chat/presentation/providers/chat_lazy_persistence_test.dart`

**Interfaces:**
- Produces: `ConversationService.persistAsync` accepts a `ChatSnapshot` whose
  `conversations` are the hydrated ones only; the bridge already diffs ids.
- Consumes: `_hydratedIds` from Task 3.

- [ ] **Step 1: Write the failing test**

Seed two stored threads with messages; boot summaries-only; open `c1` and send a turn; assert the repository's `c2` still has both original messages and `c1` gained the answer. Also rename `c2` via the title-only repository call and assert its messages survive.
- [ ] **Step 2: Run → FAIL (persistence writes the placeholder and empties `c2`).**
- [ ] **Step 3: Filter the snapshot**

Before `persistAsync`/`saveActiveId`, keep only conversations in `_hydratedIds`; the repository bridge's id diff must not treat an omitted placeholder as a delete. Delete/clear keep passing the affected ids explicitly.
- [ ] **Step 4: Run the lazy persistence test + full suite → PASS.**
- [ ] **Step 5: Commit** `fix(chat): never overwrite an unloaded thread`

### Task 5: Repository-backed export and search

**Files:**
- Modify: `lib/features/chat/presentation/screens/conversations_screen.dart`
- Modify: `lib/features/chat/presentation/providers/chat_provider.dart` (export lookup)
- Test: `test/features/chat/presentation/screens/conversations_lazy_actions_test.dart`

**Interfaces:**
- Consumes: `ConversationRepository.load(id)`, `searchTitles`, `searchMessages`.

- [ ] **Step 1: Write the failing tests**

(a) Export a conversation not hydrated in state → the clipboard receives its stored messages. (b) Search a body term present only in an old stored thread → its title appears.
- [ ] **Step 2: Run → FAIL (export uses the empty placeholder; search misses it).**
- [ ] **Step 3: Implement**

Export: when the repository is installed and the state copy has empty messages, `await load(id)` before building the Markdown. Search: debounce into a small `AsyncNotifier` that merges `searchTitles` + `searchMessages`; keep `ConversationSearchIndex` as the prefs/web fallback. Do not change the 200 ms debounce or the empty-state copy.
- [ ] **Step 4: Run the new tests + conversation search/rename/export tests → PASS.**
- [ ] **Step 5: Commit** `feat(chat): export and search threads from the repository`

### Task 6: Page older messages into the open thread

**Files:**
- Modify: `lib/features/chat/presentation/providers/chat_provider.dart`
- Modify: `lib/features/chat/presentation/widgets/message_list.dart`
- Test: `test/features/chat/presentation/providers/chat_message_paging_test.dart`

**Interfaces:**
- Produces: `Future<void> ChatNotifier.loadEarlier()` and
  `bool ChatNotifier.hasEarlierMessages`.
- Consumes: `ConversationRepository.loadEarlier(id, beforeSeq: …)`.

- [ ] **Step 1: Write the failing test**

Store 130 messages in `c1`; hydrate only the newest 100; call `loadEarlier()`; assert 30 older messages were prepended once, `hasEarlierMessages` becomes false, and a second call is a no-op.
- [ ] **Step 2: Run → FAIL.**
- [ ] **Step 3: Implement**

Track `oldestSeq` per conversation from the first `loadMessages`; `loadEarlier` prepends with de-duplication by message id. The message list requests it when the reversed scroll nears the top, behind a one-shot guard.
- [ ] **Step 4: Run the paging test + chat UI tests → PASS.**
- [ ] **Step 5: Commit** `feat(chat): page older messages into the open thread`

## Close-out

- Remove the `loadAll` bridge from the Drift boot path once Tasks 3–6 are green; keep it for web/prefs.
- Update `docs/architecture/migration-log.md` and README's pagination note.
- Full gates: format, analyze, full test, build_runner, debug APK, web. Push on the owner's GO.

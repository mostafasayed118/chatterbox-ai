import 'dart:async';

import 'dart:typed_data';

import 'package:chat_ai_app/core/ai/domain/ai_gateway.dart';
import 'package:chat_ai_app/core/ai/domain/ai_model.dart';
import 'package:chat_ai_app/core/ai/domain/ai_types.dart';
import 'package:chat_ai_app/core/ai/domain/context_budget.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/advanced_settings_provider.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/ai_providers.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/effective_model_provider.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/system_prompt_provider.dart';
import 'package:chat_ai_app/features/chat/domain/entities/chat_notice.dart';
import 'package:chat_ai_app/features/chat/domain/entities/chat_state.dart';
import 'package:chat_ai_app/features/chat/domain/entities/attachment.dart';
import 'package:chat_ai_app/features/chat/domain/entities/draft_attachment.dart';
import 'package:chat_ai_app/features/chat/domain/ports/attachment_blob_store.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/domain/ports/conversation_repository.dart';
import 'package:chat_ai_app/features/chat/domain/services/conversation_service.dart';
import 'package:chat_ai_app/features/chat/domain/services/web_search_context.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversation_providers.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversation_repository_provider.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/chat_turn_runner.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/draft_attachment_provider.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/initial_chat_snapshot.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/persistence_status.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/streaming_answer.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/usage_meter.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/web_search_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Owns the conversation threads and drives the AI backend.
class ChatNotifier extends Notifier<ChatState> {
  late ConversationService _repository;

  /// The streaming-bubble owner captured at build time so disposal can clear a
  /// bubble left behind by an abandoned request without touching `ref` late.
  late final StreamingAnswerNotifier _streamingAnswers;

  /// Set when the provider is disposed, so a stream that ends afterwards does
  /// not touch state that no longer exists.
  bool _disposed = false;

  /// Bumped whenever a thread is cleared, removed or replaced, so an in-flight
  /// reply that belongs to the old state is discarded instead of landing in a
  /// thread the user has moved on from.
  final Map<String, int> _generations = <String, int>{};

  /// Runs the provider stream and classifies its terminal outcome.
  final ChatTurnRunner _runner = ChatTurnRunner();

  /// The writer's stable failure callback, so disposal can clear exactly the
  /// listener this notifier installed.
  late final void Function() _onWriteFailed = _reportPersistenceFailure;

  /// Bumped for every request, so a late stream from an older request can
  /// never update or clear a newer request's bubble.
  int _requestSequence = 0;

  /// Bumped for every open, so an older lazy load cannot override a newer one.
  int _openSequence = 0;

  /// Ids whose transcripts are in memory. Everything else is a summary
  /// placeholder until [open] or [send] hydrates it.
  late final Set<String> _hydratedIds;

  /// Oldest message sequence loaded per thread, when a window is partial.
  final Map<String, int?> _oldestSeq = <String, int?>{};

  /// Whether older messages remain on disk for a thread.
  final Map<String, bool> _hasEarlier = <String, bool>{};

  /// Prevents two concurrent earlier-page loads for the same thread.
  final Set<String> _loadingEarlier = <String>{};

  /// Per-thread generation. Bumping one thread must NOT abandon a request that
  /// belongs to a different thread.
  int _generationOf(String conversationId) => _generations[conversationId] ?? 0;

  /// Kept for clear(): a cleared thread keeps its id, so it needs a new
  /// generation to abandon the request that was running in it.
  void _bumpGeneration(String conversationId) {
    _generations[conversationId] = _generationOf(conversationId) + 1;
  }

  @override
  ChatState build() {
    _disposed = false;
    _repository = ref.read(conversationServiceProvider);
    _repository.setWriteFailureListener(_onWriteFailed);
    ref.onDispose(() => _repository.clearWriteFailureListener(_onWriteFailed));
    _streamingAnswers = ref.read(streamingAnswerProvider.notifier);
    ref.onDispose(_disposeActiveStream);
    final snapshot = ref.read(initialChatSnapshotProvider);
    final ChatState initial;
    if (snapshot == null) {
      initial = _repository.loadInitialState();
      _hydratedIds = <String>{
        for (final conversation in initial.conversations) conversation.id,
      };
    } else {
      initial = _repository.stateFromSnapshot(snapshot);
      _hydratedIds = ref
          .read(initialHydratedConversationIdsProvider)
          .intersection(<String>{
            for (final conversation in initial.conversations) conversation.id,
          });
      if (snapshot.conversations.isEmpty) {
        // stateFromSnapshot started a fresh thread; it has no stored transcript
        // to load, so it is already hydrated.
        _hydratedIds.add(initial.activeId!);
      }
    }
    for (final MapEntry<String, MessageWindow> entry
        in ref.read(initialMessageWindowsProvider).entries) {
      _oldestSeq[entry.key] = entry.value.oldestSeq;
      _hasEarlier[entry.key] = entry.value.hasEarlier;
    }
    return initial;
  }

  /// Conversations safe to write: loaded and not a partial window.
  ///
  /// A thread with `_hasEarlier == true` only holds the newest page; writing it
  /// would replace the stored transcript with that page and delete the rest.
  List<Conversation> _persistableConversations() => <Conversation>[
    for (final conversation in state.conversations)
      if (_hydratedIds.contains(conversation.id) &&
          _hasEarlier[conversation.id] != true)
        conversation,
  ];

  /// Loads [id]'s transcript and replaces its summary placeholder.
  Future<bool> _hydrate(String id) async {
    final repository = ref.read(conversationRepositoryOrNullProvider);
    if (repository == null) return false;
    try {
      final Conversation? loaded = await repository.load(id);
      if (_disposed || loaded == null) return false;
      _hydratedIds.add(id);
      _oldestSeq.remove(id);
      _hasEarlier[id] = false;
      state = _repository.withConversation(state, loaded);
      return true;
    } on Object {
      return false;
    }
  }

  /// Sends [text] to the model and appends the outcome.
  ///
  /// Never throws: failures become an error message in the transcript.
  Future<void> send(
    String text, {
    List<NormalizedAttachment> attachments = const <NormalizedAttachment>[],
  }) async {
    if (_disposed) return;
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    final settings = await ref.read(advancedSettingsProvider.future);
    if (trimmed.length > settings.maxInputChars) return;
    final String? activeId = state.activeId;
    if (activeId != null &&
        (!_hydratedIds.contains(activeId) || _hasEarlier[activeId] == true)) {
      final bool hydrated = await _hydrate(activeId);
      if (!hydrated || _disposed) return;
    }
    await _beginTurn(
      <Message>[
        ...state.messages,
        Message(
          text: trimmed,
          role: MessageRole.user,
          attachments: <Attachment>[
            for (final NormalizedAttachment attachment in attachments)
              attachment.attachment,
          ],
        ),
      ],
      attachmentParts: <String, NormalizedAttachment>{
        for (final NormalizedAttachment attachment in attachments)
          attachment.attachment.id: attachment,
      },
    );
  }

  /// Drops the last assistant answer and asks the model again.
  ///
  /// Kept as the error-path entry point: Retry and Regenerate are the same
  /// operation, so a successful answer can be regenerated too.
  Future<void> retry() => regenerate();

  /// Regenerates the last answer, whether it succeeded or failed.
  ///
  /// Only the last turn is dropped - a Regenerate control on a stale bubble
  /// must not delete a newer answer. Refuses when that would leave a transcript
  /// with no user turn at all: a reply has nothing to answer.
  Future<void> regenerate() async {
    if (_disposed) return;
    final String? activeId = state.activeId;
    if (activeId != null && _hasEarlier[activeId] == true) {
      final bool hydrated = await _hydrate(activeId);
      if (!hydrated || _disposed) return;
    }
    final messages = <Message>[...state.messages];
    if (messages.isEmpty) return;
    if (messages.last.role == MessageRole.assistant) messages.removeLast();
    if (!messages.any((message) => message.isUser)) return;
    await _beginTurn(messages);
  }

  /// Replaces the last user turn with [text], drops everything after it and
  /// asks the model again.
  ///
  /// The edited turn is the last USER turn, not the newest message: after a
  /// normal answer the newest message is the assistant reply, and Edit must
  /// still be reachable for the question above it. Every turn after the edited
  /// one existed only as a reply to the old text, so it is removed; exactly one
  /// request is made for the replacement.
  ///
  /// Editing the first turn re-derives the conversation title: the stored
  /// title was derived from that text and would otherwise be stale.
  Future<void> editLastUserTurn(String text) async {
    if (_disposed) return;
    final trimmed = text.trim();
    final settings = await ref.read(advancedSettingsProvider.future);
    // The dialog enforces the cap; the provider is the last gate, so an
    // oversized value can never reach the request path.
    if (trimmed.isEmpty || trimmed.length > settings.maxInputChars) return;
    if (state.isSending) return;
    final String? activeId = state.activeId;
    if (activeId != null && _hasEarlier[activeId] == true) {
      final bool hydrated = await _hydrate(activeId);
      if (!hydrated || _disposed) return;
    }
    final messages = <Message>[...state.messages];
    final int lastUserIndex = messages.lastIndexWhere(
      (Message message) => message.isUser,
    );
    if (lastUserIndex == -1) return;
    messages.removeRange(lastUserIndex + 1, messages.length);
    messages[lastUserIndex] = Message(text: trimmed, role: MessageRole.user);
    await _beginTurn(messages, rederiveTitle: lastUserIndex == 0);
  }

  /// Claims the global send slot and starts a request for [messages].
  Future<void> _beginTurn(
    List<Message> messages, {
    bool rederiveTitle = false,
    Map<String, NormalizedAttachment> attachmentParts =
        const <String, NormalizedAttachment>{},
  }) async {
    if (_disposed) return;
    // The global slot, not the active thread, decides whether a send is
    // allowed: a request in another thread still holds it.
    if (state.isSending) return;
    final conversationId = state.activeId;
    if (conversationId == null) return;
    _clearStaleStreaming();
    state = _repository.apply(
      state,
      conversationId,
      messages,
      claimSending: true,
      rederiveTitle: rederiveTitle,
    );
    _persist();
    await _request(
      conversationId,
      messages,
      _generationOf(conversationId),
      attachmentParts: attachmentParts,
    );
  }

  /// Empties the active thread and cancels its in-flight answer.
  ///
  /// The state change is applied immediately; await [ChatWrite.done] for
  /// whether the durable write succeeded.
  ChatWrite clear() {
    if (_disposed) return ChatWrite(Future<bool>.value(false));
    ref.read(usageMeterProvider.notifier).clear();
    final conversationId = state.activeId;
    if (conversationId == null) return ChatWrite(Future<bool>.value(true));
    ++_openSequence;
    _bumpGeneration(conversationId);
    _cancelInFlight(conversationId: conversationId);
    _oldestSeq.remove(conversationId);
    _hasEarlier[conversationId] = false;
    state = _repository.apply(
      state,
      conversationId,
      const <Message>[],
      releaseSending: true,
      clearTitle: true,
    );
    return ChatWrite(_persistAsync());
  }

  /// Clears the one-line notice above the composer.
  void dismissNotice() {
    if (_disposed || state.notice == null) return;
    state = state.copyWith(clearNotice: true);
  }

  /// Releases the stream when the provider goes away.
  void _disposeActiveStream() {
    final int? requestId = _runner.stop();
    _disposed = true;
    try {
      // The request is abandoned; its bubble must not outlive this notifier.
      _streamingAnswers.clear(requestId: requestId);
    } catch (_) {
      // The whole provider scope may be tearing down with it.
    }
  }

  /// Cancels the in-flight answer, keeping the text received so far.
  ///
  /// This is a deliberate end, not a failure: the partial answer stays in the
  /// transcript, no error bubble appears, the in-flight slot is released so
  /// the user can send again, and the thread is written to disk once.
  ///
  /// Does not bump the generation: the request legitimately ended here.
  void stop() {
    if (_disposed) return;
    if (!_runner.isRunning) return;
    final int? requestId = _runner.stop();

    final String? conversationId = state.sendingConversationId;
    if (conversationId != null) {
      final StreamingAnswer? answer = ref.read(streamingAnswerProvider);
      final messages = <Message>[
        ..._repository.messagesOf(state, conversationId),
      ];
      // A reasoning-only partial is still an answer worth keeping; only a
      // whitespace/no-content stream must not leave a blank bubble.
      final bool hasContent =
          answer != null &&
          answer.conversationId == conversationId &&
          (answer.text.trim().isNotEmpty || answer.reasoning.trim().isNotEmpty);
      if (hasContent) {
        messages.add(
          Message(
            text: answer.text,
            role: MessageRole.assistant,
            reasoning: answer.reasoning.isEmpty ? null : answer.reasoning,
          ),
        );
      }
      ref
          .read(streamingAnswerProvider.notifier)
          .clear(conversationId: conversationId, requestId: requestId);
      state = _repository.apply(
        state,
        conversationId,
        messages,
        releaseSending: true,
      );
      _persist();
    }
  }

  /// Creates and activates a new empty thread.
  ///
  /// Loading and creation are never capped: a history at or above the old
  /// creation limit still gets a new thread. The limit constant remains as
  /// guidance for any future retention policy; it is not enforced here.
  ///
  /// Does NOT bump the generation: an in-flight answer still belongs to the
  /// thread that asked for it, and lands there (in the background) rather than
  /// being thrown away.
  bool newConversation() {
    if (_disposed) return false;
    ref.read(usageMeterProvider.notifier).clear();
    ++_openSequence;
    _clearStaleStreaming();
    // The sending id is kept so a request in the old thread still reports as
    // "sending" globally and cannot be double-submitted.
    final Conversation fresh = _repository.freshConversation();
    _hydratedIds.add(fresh.id);
    _oldestSeq.remove(fresh.id);
    _hasEarlier[fresh.id] = false;
    state = _repository.withConversation(state, fresh);
    _persist();
    return true;
  }

  /// Activates an existing thread, loading it from the repository when it is
  /// not in memory yet.
  ///
  /// Allowed while a request is in flight: the reply is routed by id, so
  /// switching threads cannot misplace it. Only the active id is written; the
  /// transcripts are not re-encoded.
  Future<void> open(String id) async {
    if (_disposed) return;
    ref.read(usageMeterProvider.notifier).clear();
    final int sequence = ++_openSequence;
    final int index = state.conversations.indexWhere((c) => c.id == id);
    if (index != -1 && _hydratedIds.contains(id)) {
      _clearStaleStreaming();
      state = state.copyWith(activeId: id);
      unawaited(_persistActiveId(id));
      return;
    }
    final repository = ref.read(conversationRepositoryOrNullProvider);
    if (repository == null) return;
    try {
      if (index == -1) {
        final Conversation? loaded = await repository.load(id);
        if (_disposed || sequence != _openSequence || loaded == null) return;
        _hydratedIds.add(id);
        _oldestSeq.remove(id);
        _hasEarlier[id] = false;
        _clearStaleStreaming();
        state = _repository.withConversation(state, loaded);
        state = state.copyWith(activeId: id);
        unawaited(_persistActiveId(id));
        return;
      }
      final MessagePage page = await repository.loadMessages(id, limit: 100);
      if (_disposed || sequence != _openSequence) return;
      final int currentIndex = state.conversations.indexWhere(
        (c) => c.id == id,
      );
      if (currentIndex == -1) return;
      final Conversation placeholder = state.conversations[currentIndex];
      final Conversation loaded = placeholder.copyWith(messages: page.items);
      _hydratedIds.add(id);
      _oldestSeq[id] = page.oldestSeq;
      _hasEarlier[id] = page.hasMore;
      _clearStaleStreaming();
      state = _repository.withConversation(state, loaded);
      state = state.copyWith(activeId: id);
      unawaited(_persistActiveId(id));
    } on Object {
      // A read failure leaves the current thread in place; the tap can retry.
      // It must not escape as an unhandled async error behind a pop.
    }
  }

  /// Whether older messages remain on disk for the active thread.
  bool get hasEarlierMessages => _hasEarlier[state.activeId] ?? false;

  /// Prepends the previous message window to the active thread.
  ///
  /// Older turns already exist on disk, so this never writes. A no-op while a
  /// page is loading or when the thread has no earlier messages.
  Future<void> loadEarlier() async {
    if (_disposed) return;
    final String? id = state.activeId;
    if (id == null || _hasEarlier[id] != true) return;
    final int? beforeSeq = _oldestSeq[id];
    if (beforeSeq == null || !_loadingEarlier.add(id)) return;
    final repository = ref.read(conversationRepositoryOrNullProvider);
    if (repository == null) {
      _loadingEarlier.remove(id);
      return;
    }
    try {
      final MessagePage page = await repository.loadEarlier(
        id,
        beforeSeq: beforeSeq,
        limit: 100,
      );
      if (_disposed || _hasEarlier[id] != true || _oldestSeq[id] != beforeSeq) {
        // A send/full hydrate, clear or delete changed the window while this
        // page was in flight; applying it would duplicate or resurrect turns.
        return;
      }
      final int index = state.conversations.indexWhere((c) => c.id == id);
      if (index == -1) return;
      final Conversation conversation = state.conversations[index];
      state = _repository.replaceMessages(state, id, <Message>[
        ...page.items,
        ...conversation.messages,
      ]);
      _oldestSeq[id] = page.oldestSeq;
      _hasEarlier[id] = page.hasMore;
    } on Object {
      // Keep the current page; scrolling again retries.
    } finally {
      _loadingEarlier.remove(id);
    }
  }

  /// Deletes a thread. Deleting the active one activates the newest survivor.
  ///
  /// Applies the state immediately; await [ChatWrite.done] for whether the
  /// durable write succeeded.
  ChatWrite deleteConversation(String id) {
    if (_disposed) return ChatWrite(Future<bool>.value(false));
    final bool wasActive = state.activeId == id;
    // Forgetting the generation is enough to abandon an in-flight request for
    // this id (abandoned() also checks that the thread still exists), and it
    // bounds the map to live conversations instead of the whole process.
    _generations.remove(id);
    _cancelInFlight(conversationId: id);
    // Deleting the thread that owns the request releases the slot; otherwise a
    // deleted thread would keep the app locked in "sending" forever.
    final bool ownedSlot = state.sendingConversationId == id;
    _hydratedIds.remove(id);
    _oldestSeq.remove(id);
    _hasEarlier.remove(id);
    _loadingEarlier.remove(id);
    state = _repository.withoutConversation(state, id);
    if (ownedSlot) state = state.copyWith(clearSending: true);
    final String? survivor = state.activeId;
    if (wasActive && survivor != null && !_hydratedIds.contains(survivor)) {
      // The newest survivor can be a summary placeholder; load it so deleting
      // the active thread does not leave a history thread looking empty.
      unawaited(open(survivor));
    }
    if (_repository.supportsPartialWrites) {
      final fallback = (
        conversations: _persistableConversations(),
        activeId: state.activeId,
      );
      return ChatWrite(
        _repository.deletePersisted(
          id,
          () =>
              _disposed
                  ? fallback
                  : (
                    conversations: _persistableConversations(),
                    activeId: state.activeId,
                  ),
        ),
      );
    }
    return ChatWrite(_persistAsync());
  }

  /// Retitles a saved thread.
  ///
  /// Applies the state change immediately; await [ChatWrite.done] for whether
  /// the durable write succeeded. Blank titles are refused and leave both the
  /// state and the stored record untouched. A rename that does not change the
  /// title is a successful no-op: no timestamp bump, no reorder and no write.
  ChatWrite renameConversation(String id, String title) {
    if (_disposed) return ChatWrite(Future<bool>.value(false));
    final trimmed = title.trim();
    if (trimmed.isEmpty || !_repository.contains(state, id)) {
      return ChatWrite(Future<bool>.value(false));
    }
    return ChatWrite(_renamePersisted(id, trimmed));
  }

  Future<bool> _renamePersisted(String id, String title) async {
    if (_hasEarlier[id] == true) {
      // The transcript is a partial window; writing it would delete the older
      // messages, so change the title in place through the repository.
      final repository = ref.read(conversationRepositoryOrNullProvider);
      if (repository != null) {
        try {
          await repository.rename(id, title);
          if (_disposed) return false;
          state = _repository.renameConversation(state, id, title);
          return true;
        } on Object {
          return false;
        }
      }
    }
    if (!_hydratedIds.contains(id)) {
      final bool hydrated = await _hydrate(id);
      if (!hydrated || _disposed) return false;
    }
    final previous = state;
    state = _repository.renameConversation(state, id, title);
    if (identical(state, previous)) return true;
    return _persistAsync();
  }

  /// Sets or clears the instructions that apply to the active thread only.
  ///
  /// Applies the state change immediately; await [ChatWrite.done] for whether
  /// the durable write succeeded. A blank value clears them.
  ChatWrite setConversationInstructions(String text) {
    if (_disposed) return ChatWrite(Future<bool>.value(false));
    final String? id = state.activeId;
    if (id == null || !_repository.contains(state, id)) {
      return ChatWrite(Future<bool>.value(false));
    }
    final String trimmed = text.trim();
    return ChatWrite(
      _setInstructionsPersisted(id, trimmed.isEmpty ? null : trimmed),
    );
  }

  Future<bool> _setInstructionsPersisted(String id, String? prompt) async {
    if (_hasEarlier[id] == true) {
      // The transcript is a partial window; writing it would delete the older
      // messages, so change the instructions in place through the repository.
      final repository = ref.read(conversationRepositoryOrNullProvider);
      if (repository != null) {
        try {
          await repository.setSystemPrompt(id, prompt);
          if (_disposed) return false;
          state = _repository.setSystemPrompt(state, id, prompt);
          return true;
        } on Object {
          return false;
        }
      }
    }
    if (!_hydratedIds.contains(id)) {
      final bool hydrated = await _hydrate(id);
      if (!hydrated || _disposed) return false;
    }
    final previous = state;
    state = _repository.setSystemPrompt(state, id, prompt);
    if (identical(state, previous)) return true;
    return _persistAsync();
  }

  /// Removes every saved thread and starts over.
  ///
  /// The store clear is awaited so a legacy whole-history blob cannot survive,
  /// and the fresh snapshot is written exactly once after it. Returns false
  /// when the durable clear failed.
  Future<bool> deleteAllConversations() async {
    if (_disposed) return false;
    ++_openSequence;
    _cancelInFlight();
    _generations.clear();
    ref.read(streamingAnswerProvider.notifier).clear();
    state = _repository.restarted();
    _hydratedIds
      ..clear()
      ..add(state.activeId!);
    _oldestSeq.clear();
    _hasEarlier.clear();
    _loadingEarlier.clear();
    final snapshot = (
      conversations: state.conversations,
      activeId: state.activeId,
    );
    return _repository.clearAll(
      () =>
          _disposed
              ? snapshot
              : (conversations: state.conversations, activeId: state.activeId),
    );
  }

  /// Cancels the in-flight request when it belongs to [conversationId], or
  /// any request when no id is given, and clears its streaming bubble.
  void _cancelInFlight({String? conversationId}) {
    final String? owner = state.sendingConversationId;
    if (conversationId != null && owner != conversationId) return;
    final int? requestId = _runner.stop();
    if (owner != null) _clearStreaming(owner, requestId: requestId);
  }

  Future<void> _request(
    String conversationId,
    List<Message> sent,
    int generation, {
    Map<String, NormalizedAttachment> attachmentParts =
        const <String, NormalizedAttachment>{},
  }) async {
    final int requestId = ++_requestSequence;
    bool abandoned() =>
        _disposed ||
        generation != _generationOf(conversationId) ||
        !_repository.contains(state, conversationId);

    AiGateway? gateway;
    try {
      gateway = ref.read(aiGatewayProvider);
    } on UnimplementedError {
      gateway = null;
    }
    ChatNotice? trimNotice;
    final ChatTurnOutcome? outcome;
    if (gateway == null) {
      // A scope without appOverrides() has no backend. Fail the turn instead
      // of leaving the send slot claimed and the UI stuck on "sending".
      outcome = const ChatTurnFailure(message: '', code: ChatErrorCode.unknown);
    } else {
      outcome = await _runGateway(
        gateway,
        conversationId: conversationId,
        sent: sent,
        requestId: requestId,
        abandoned: abandoned,
        attachmentParts: attachmentParts,
        onTrim: (int dropped) {
          trimNotice = ChatNotice(
            ChatNoticeKind.contextTrimmed,
            droppedCount: dropped,
          );
        },
      );
    }
    if (outcome == null) return;

    switch (outcome) {
      case ChatTurnAnswer(
        :final String text,
        :final String reasoning,
        :final bool truncated,
        :final int? promptTokens,
        :final int? completionTokens,
      ):
        ref
            .read(usageMeterProvider.notifier)
            .report(
              promptTokens: promptTokens,
              completionTokens: completionTokens,
            );
        state = _repository.apply(state, conversationId, <Message>[
          ..._repository.messagesOf(state, conversationId),
          Message(
            text: text,
            role: MessageRole.assistant,
            reasoning: reasoning.isEmpty ? null : reasoning,
            truncated: truncated,
          ),
        ], releaseSending: true);
      case ChatTurnFailure(:final String message, :final ChatErrorCode code):
        state = _repository.apply(state, conversationId, <Message>[
          ..._repository.messagesOf(state, conversationId),
          Message(
            text: message,
            role: MessageRole.assistant,
            status: MessageStatus.error,
            error: message,
            errorCode: code,
          ),
        ], releaseSending: true);
    }
    if (trimNotice != null) {
      state = state.copyWith(notice: trimNotice);
    }
    if (outcome is ChatTurnAnswer && outcome.notice != null) {
      state = state.copyWith(notice: outcome.notice);
    }
    _clearStreaming(conversationId, requestId: requestId);
    // Exactly one write for the terminal answer; streamed chunks never touched
    // the disk.
    await _persistAsync();
  }

  /// The parts one message contributes to a request.
  ///
  /// The turn being sent has live bytes in [pending]. Older image turns are
  /// re-read from the encrypted blob store, bounded to the newest few turns.
  Future<List<AiPart>> _partsFor(
    Message message,
    Map<String, NormalizedAttachment> pending, {
    required bool loadPersistedImages,
  }) async {
    final List<AiPart> parts = <AiPart>[];
    if (message.text.isNotEmpty) parts.add(TextPart(message.text));

    for (final Attachment attachment in message.attachments) {
      final NormalizedAttachment? normalized = pending[attachment.id];
      bool imageAdded = false;
      if (normalized is ImageAttachment) {
        parts.add(ImagePart(bytes: normalized.bytes, mime: attachment.mime));
        imageAdded = true;
      } else {
        final String? path = attachment.localPath;
        if (loadPersistedImages &&
            attachment.kind == InputKind.image &&
            path != null) {
          final Uint8List? bytes = await _blobStoreOrNull()?.read(path);
          if (bytes != null) {
            parts.add(ImagePart(bytes: bytes, mime: attachment.mime));
            imageAdded = true;
          }
        }
      }
      // A description is only needed when no image part was sent.
      final String? derived = attachment.derivedText;
      if (!imageAdded && derived != null && derived.isNotEmpty) {
        parts.add(TextPart('\n\n[${attachment.name}]\n$derived'));
      }
    }
    return parts;
  }

  /// The saved instructions of [conversationId], or null when this thread has
  /// none.
  String? _instructionsFor(String conversationId) {
    for (final conversation in state.conversations) {
      if (conversation.id == conversationId) return conversation.systemPrompt;
    }
    return null;
  }

  AttachmentBlobStore? _blobStoreOrNull() {
    try {
      return ref.read(attachmentBlobStoreProvider);
    } on UnimplementedError {
      return null;
    }
  }

  Future<bool> _modelSupportsVision() async {
    final String modelId = ref.read(effectiveModelProvider);
    List<AiModel> models = const <AiModel>[];
    try {
      models = await ref.read(aiModelsProvider.future);
    } on Object {
      // A failed catalog fetch falls back to the known metadata below.
    }
    for (final AiModel model in models) {
      if (model.id == modelId) return model.supportsVision;
    }
    return AiModel.fromId(modelId).supportsVision;
  }

  /// Fetches results for the newest user turn when the globe is on.
  ///
  /// Returns null when search is off, found nothing, or failed. The send
  /// still proceeds; the root listener explains the empty/failed case.
  Future<String?> _webSearchContext(List<Message> sent) async {
    final port = ref.read(webSearchPortProvider);
    if (!ref.read(webSearchEnabledProvider) || port == null) return null;
    Message? query;
    for (var index = sent.length - 1; index >= 0; index--) {
      if (!sent[index].isUser) continue;
      query = sent[index];
      break;
    }
    if (query == null) return null;
    final String text = query.text.trim();
    if (text.isEmpty) return null;
    // A wall of pasted text is not a search query; the first line is.
    final String trimmed = text.length > 400 ? text.substring(0, 400) : text;
    try {
      final results = await port.search(trimmed, limit: 5);
      if (results.isEmpty) {
        ref
            .read(webSearchNoticeProvider.notifier)
            .report(WebSearchNotice.empty);
        return null;
      }
      return buildWebSearchContext(trimmed, results);
    } on Object {
      ref.read(webSearchNoticeProvider.notifier).report(WebSearchNotice.failed);
      return null;
    }
  }

  Future<ChatTurnOutcome?> _runGateway(
    AiGateway gateway, {
    required String conversationId,
    required List<Message> sent,
    required int requestId,
    required bool Function() abandoned,
    required Map<String, NormalizedAttachment> attachmentParts,
    required void Function(int droppedCount) onTrim,
  }) async {
    final settings = await ref.read(advancedSettingsProvider.future);
    final String systemPrompt = <String>[
      ref.read(systemPromptProvider).trim(),
      if (_instructionsFor(conversationId) case final String prompt) prompt,
    ].where((String part) => part.isNotEmpty).join('\n\n');
    final String? searchContext = await _webSearchContext(sent);
    final int lastUserIndex = sent.lastIndexWhere(
      (Message message) => message.isUser,
    );
    final messages = <AiMessage>[
      if (systemPrompt.isNotEmpty)
        AiMessage(role: AiRole.system, parts: <AiPart>[TextPart(systemPrompt)]),
    ];
    final bool vision = await _modelSupportsVision();
    for (var index = 0; index < sent.length; index++) {
      final Message message = sent[index];
      if (message.isError) continue;
      messages.add(
        AiMessage(
          role: message.isUser ? AiRole.user : AiRole.assistant,
          parts: <AiPart>[
            // A separate system message was ignored by one model; the newest
            // question carries its results so the answer has to face them.
            if (searchContext != null && index == lastUserIndex)
              TextPart('$searchContext\n\n'),
            ...await _partsFor(
              message,
              attachmentParts,
              loadPersistedImages: vision && index >= sent.length - 4,
            ),
          ],
        ),
      );
    }
    final plan = planContext(
      messages: messages,
      policy: settings.contextPolicy,
      budgetTokens: settings.contextBudgetTokens,
    );
    if (plan.droppedCount > 0 && settings.showTrimNotice) {
      onTrim(plan.droppedCount);
    }

    final request = AiRequest(
      modelId: ref.read(effectiveModelProvider),
      messages: plan.messages,
      options: AiOptions(
        maxTokens: settings.maxTokens,
        temperature: settings.temperature,
        topP: settings.topP,
        seed: settings.seed,
        stop: settings.stop.isEmpty ? null : settings.stop,
      ),
    );

    return _runner.runGateway(
      () => gateway.stream(request),
      conversationId: conversationId,
      requestId: requestId,
      abandoned: abandoned,
      streaming: ref.read(streamingAnswerProvider.notifier),
      clearStreaming:
          () => _clearStreaming(conversationId, requestId: requestId),
    );
  }

  void _clearStreaming(String conversationId, {int? requestId}) {
    if (_disposed) return;
    ref
        .read(streamingAnswerProvider.notifier)
        .clear(conversationId: conversationId, requestId: requestId);
  }

  /// A leftover answer that no live request owns must not linger.
  void _clearStaleStreaming() {
    if (_disposed) return;
    final StreamingAnswer? answer = ref.read(streamingAnswerProvider);
    if (answer == null) return;
    if (answer.conversationId == state.sendingConversationId) return;
    ref.read(streamingAnswerProvider.notifier).clear();
  }

  /// Fire-and-forget persistence for synchronous mutations.
  void _persist() {
    unawaited(_persistAsync());
  }

  /// Fire-and-forget active-id write; a failure still reaches the UI.
  Future<void> _persistActiveId(String id) async {
    final bool saved = await _repository.persistActiveId(id);
    if (!saved) _reportPersistenceFailure();
  }

  /// Writes the current state and reports whether the write succeeded.
  Future<bool> _persistAsync() {
    if (_disposed) return Future<bool>.value(true);
    final bool partial = _repository.supportsPartialWrites;
    // Captured now so a queued follow-up after disposal cannot read a dead
    // notifier. While alive, the writer re-reads the live state as before.
    final fallback = (
      conversations:
          partial ? _persistableConversations() : state.conversations,
      activeId: state.activeId,
    );
    return _persistSnapshot(fallback);
  }

  Future<bool> _persistSnapshot(
    ({List<Conversation> conversations, String? activeId}) fallback,
  ) {
    // The writer's listener reports a failed coalesced write exactly once;
    // reading a generation here would collapse two fast failures into one.
    if (_repository.supportsPartialWrites) {
      return _repository.persistHydrated(
        () =>
            _disposed
                ? fallback
                : (
                  conversations: _persistableConversations(),
                  activeId: state.activeId,
                ),
      );
    }
    return _repository.persistAsync(
      () =>
          _disposed
              ? fallback
              : (conversations: state.conversations, activeId: state.activeId),
    );
  }

  void _reportPersistenceFailure() {
    if (_disposed) return;
    ref.read(persistenceStatusProvider.notifier).reportFailure();
  }
}

final chatProvider = NotifierProvider<ChatNotifier, ChatState>(
  ChatNotifier.new,
);

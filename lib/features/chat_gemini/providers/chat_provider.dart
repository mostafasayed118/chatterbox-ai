import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ai/ai_providers.dart';
import '../../../core/ai/ai_service.dart';
import '../../../core/storage/conversation.dart';
import '../../../core/utils/app_strings.dart';
import '../model/message.dart';

/// Lifecycle of a chat turn.
enum ChatStatus {
  /// Idle, waiting for the user.
  idle,

  /// A request is in flight.
  sending,

  /// The last request failed.
  error,
}

/// Immutable chat state: every saved thread plus the active one.
class ChatState {
  const ChatState({
    this.conversations = const <Conversation>[],
    this.activeId,
    this.status = ChatStatus.idle,
    this.sendingConversationId,
    this.errorMessage,
  });

  /// All threads, newest first.
  final List<Conversation> conversations;

  /// The thread currently shown.
  final String? activeId;

  final ChatStatus status;

  /// Which thread the in-flight request belongs to, if any.
  final String? sendingConversationId;

  final String? errorMessage;

  Conversation? get active {
    for (final conversation in conversations) {
      if (conversation.id == activeId) return conversation;
    }
    return null;
  }

  /// Messages of the active thread.
  List<Message> get messages => active?.messages ?? const <Message>[];

  /// Any request is in flight. Used to refuse a second concurrent send, which
  /// would double-bill the provider.
  /// ANY request is in flight. Derived from [sendingConversationId], not from
  /// [status]: clearing or deleting a DIFFERENT thread must not make the app
  /// believe it is idle and accept a second concurrent request.
  bool get isSending => sendingConversationId != null;

  /// The ACTIVE thread has a request in flight. Drives the composer spinner:
  /// a request running in another thread must not disable this one.
  bool get isActiveSending => sendingConversationId == activeId;

  ChatState copyWith({
    List<Conversation>? conversations,
    String? activeId,
    ChatStatus? status,
    String? sendingConversationId,
    String? errorMessage,
    bool clearError = false,
    bool clearActiveId = false,
    bool clearSending = false,
  }) {
    return ChatState(
      conversations: conversations ?? this.conversations,
      activeId: clearActiveId ? null : (activeId ?? this.activeId),
      status: status ?? this.status,
      sendingConversationId:
          clearSending
              ? null
              : (sendingConversationId ?? this.sendingConversationId),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is ChatState &&
            other.activeId == activeId &&
            other.status == status &&
            other.sendingConversationId == sendingConversationId &&
            other.errorMessage == errorMessage &&
            listEquals(other.conversations, conversations));
  }

  @override
  int get hashCode => Object.hash(
    activeId,
    status,
    sendingConversationId,
    errorMessage,
    Object.hashAll(conversations),
  );
}

/// Owns the conversation threads and drives the AI backend.
class ChatNotifier extends Notifier<ChatState> {
  static const int _maxConversations = 100;

  /// Monotonic suffix that keeps ids unique within a process.
  static int _idSequence = 0;

  /// Bumped whenever a thread is cleared, removed or replaced, so an in-flight
  /// reply that belongs to the old state is discarded instead of landing in a
  /// thread the user has moved on from.
  final Map<String, int> _generations = <String, int>{};

  /// The stream of the request currently in flight, if any.
  StreamSubscription<AiStreamEvent>? _activeStream;

  /// Completed when the active stream ends, fails or is stopped. It sits
  /// beside [_activeStream] because `Stream.listen` has no cancel callback
  /// in Dart 3.13, so [stop] needs a way to release the awaiting request.
  Completer<void>? _activeStreamDone;

  /// Per-thread generation. Bumping one thread must NOT abandon a request that
  /// belongs to a different thread.
  int _generationOf(String conversationId) => _generations[conversationId] ?? 0;

  /// Kept for clear(): a cleared thread keeps its id, so it needs a new
  /// generation to abandon the request that was running in it.
  void _bumpGeneration(String conversationId) {
    _generations[conversationId] = _generationOf(conversationId) + 1;
  }

  /// Last timestamp handed out. DateTime.now() is millisecond-resolution (and
  /// quantised to ~15 ms on Windows), so two updates would tie and the
  /// newest-first ordering would flake. This clock is strictly increasing.
  static int _lastUpdatedAtMs = 0;

  static int _nowMs() {
    final now = DateTime.now().millisecondsSinceEpoch;
    final next = now > _lastUpdatedAtMs ? now : _lastUpdatedAtMs + 1;
    _lastUpdatedAtMs = next;
    return next;
  }

  @override
  ChatState build() {
    final store = ref.read(conversationStoreProvider);
    final saved = store.loadAll();
    if (saved.isEmpty) {
      final fresh = _freshConversation();
      return ChatState(
        conversations: <Conversation>[fresh],
        activeId: fresh.id,
      );
    }
    final savedActiveId = store.loadActiveId();
    final activeId =
        saved.any((c) => c.id == savedActiveId)
            ? savedActiveId!
            : saved.first.id;
    // Keep the monotonic clock ahead of anything already on disk.
    for (final conversation in saved) {
      if (conversation.updatedAtMs > _lastUpdatedAtMs) {
        _lastUpdatedAtMs = conversation.updatedAtMs;
      }
    }
    return ChatState(conversations: saved, activeId: activeId);
  }

  /// Sends [text] to the model and appends the outcome.
  ///
  /// Never throws: failures become an error message in the transcript.
  Future<void> send(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    // Must consult the global slot, not status: clearing another thread sets
    // status to idle while a request is still on the wire.
    if (state.isSending) return;
    final conversationId = state.activeId;
    if (conversationId == null) return;

    final messages = <Message>[
      ...state.messages,
      Message(text: trimmed, role: MessageRole.user),
    ];
    _updateConversation(
      conversationId,
      messages,
      status: ChatStatus.sending,
      clearError: true,
    );
    await _request(conversationId, messages, _generationOf(conversationId));
  }

  /// Drops the last assistant answer and asks the model again.
  ///
  /// Only the last turn is dropped - a Retry button on a stale error bubble
  /// must not delete a newer answer.
  Future<void> retry() async {
    // Must consult the global slot, not status: clearing another thread sets
    // status to idle while a request is still on the wire.
    if (state.isSending) return;
    final conversationId = state.activeId;
    if (conversationId == null) return;
    final messages = <Message>[...state.messages];
    if (messages.isEmpty) return;
    if (messages.last.role == MessageRole.assistant) {
      messages.removeLast();
    }
    _updateConversation(
      conversationId,
      messages,
      status: ChatStatus.sending,
      clearError: true,
    );
    await _request(conversationId, messages, _generationOf(conversationId));
  }

  /// Empties the active thread.
  void clear() {
    final conversationId = state.activeId;
    if (conversationId == null) return;
    _bumpGeneration(conversationId);
    _updateConversation(
      conversationId,
      const <Message>[],
      status: ChatStatus.idle,
      clearError: true,
      clearTitle: true,
    );
  }

  /// Cancels the in-flight answer, keeping the text received so far.
  ///
  /// This is a deliberate end, not a failure: the partial answer stays in the
  /// transcript, no error bubble appears, the in-flight slot is released so
  /// the user can send again, and the thread is written to disk once.
  ///
  /// Does not bump the generation: the request legitimately ended here.
  void stop() {
    final StreamSubscription<AiStreamEvent>? subscription = _activeStream;
    final Completer<void>? finished = _activeStreamDone;
    if (subscription == null && finished == null) return;
    _activeStream = null;
    _activeStreamDone = null;
    if (subscription != null) unawaited(subscription.cancel());

    final String? conversationId = state.sendingConversationId;
    if (conversationId != null) {
      _updateConversation(
        conversationId,
        _messagesOf(conversationId, const <Message>[]),
        status: ChatStatus.idle,
      );
    } else if (state.status == ChatStatus.sending) {
      state = state.copyWith(status: ChatStatus.idle, clearSending: true);
    }

    if (finished != null && !finished.isCompleted) finished.complete();
  }

  /// Creates and activates a new empty thread.
  ///
  /// Does NOT bump the generation: an in-flight answer still belongs to the
  /// thread that asked for it, and lands there (in the background) rather than
  /// being thrown away.
  void newConversation() {
    final fresh = _freshConversation();
    final conversations = _sorted(<Conversation>[
      fresh,
      ...state.conversations,
    ]);
    state = ChatState(
      conversations: _capped(conversations),
      activeId: fresh.id,
      status: state.status,
      // Kept so a request running in the old thread still reports as "sending"
      // globally and cannot be double-submitted.
      sendingConversationId: state.sendingConversationId,
    );
    _persist();
  }

  /// Activates an existing thread.
  ///
  /// Allowed while a request is in flight: the reply is routed by id, so
  /// switching threads cannot misplace it.
  void open(String id) {
    if (!state.conversations.any((c) => c.id == id)) return;
    state = state.copyWith(activeId: id, clearError: true);
    _persist();
  }

  /// Deletes a thread. Deleting the active one activates the newest survivor.
  void deleteConversation(String id) {
    // Forgetting the generation is enough to abandon an in-flight request for
    // this id (abandoned() also checks _exists), and it bounds the map to live
    // conversations instead of growing for the whole process.
    _generations.remove(id);
    final remaining = state.conversations.where((c) => c.id != id).toList();
    if (remaining.isEmpty) {
      final fresh = _freshConversation();
      state = ChatState(
        conversations: <Conversation>[fresh],
        activeId: fresh.id,
        // A request for a different thread must keep the send guard held.
        sendingConversationId: state.sendingConversationId,
        status: state.status,
      );
      _persist();
      return;
    }
    final nextActiveId =
        state.activeId == id ? _sorted(remaining).first.id : state.activeId;
    state = ChatState(
      conversations: _sorted(remaining),
      activeId: nextActiveId,
      status: state.status,
      sendingConversationId: state.sendingConversationId,
    );
    _persist();
  }

  /// Removes every saved thread and starts over.
  void deleteAllConversations() {
    _generations.clear();
    final fresh = _freshConversation();
    state = ChatState(
      conversations: <Conversation>[fresh],
      activeId: fresh.id,
      status: state.status,
      sendingConversationId: state.sendingConversationId,
    );
    _persist();
  }

  Future<void> _request(
    String conversationId,
    List<Message> sent,
    int generation,
  ) async {
    final history = _historyFor(sent);
    final content = StringBuffer();
    final reasoning = StringBuffer();
    var hasBubble = false;
    String? finishReason;
    AiException? aiFailure;
    Object? otherFailure;
    final finished = Completer<void>();

    bool abandoned() =>
        generation != _generationOf(conversationId) || !_exists(conversationId);

    // Replaces the growing assistant bubble. Persistence is skipped per chunk: a
    // token stream would otherwise write to disk a hundred times a second.
    void render({required bool done}) {
      final current = _messagesOf(conversationId, sent);
      final bubble = Message(
        text: content.toString(),
        role: MessageRole.assistant,
        reasoning: reasoning.isEmpty ? null : reasoning.toString(),
        // The provider cut the answer off at the token budget.
        truncated: done && finishReason == 'length',
      );
      final next =
          hasBubble
              ? <Message>[...current.sublist(0, current.length - 1), bubble]
              : <Message>[...current, bubble];
      hasBubble = true;
      _updateConversation(
        conversationId,
        next,
        status: done ? ChatStatus.idle : ChatStatus.sending,
        persist: done,
      );
    }

    try {
      final events = ref
          .read(aiServiceProvider)
          .stream(
            modelId: ref.read(selectedModelProvider),
            history: history,
            maxTokens: 1024,
          );
      // The subscription is stored so stop() can cancel it; completion is
      // signalled through `finished` because Stream.listen has no cancel
      // callback. `subscription` is a local so a newer request that replaced
      // _activeStream can never be cancelled by this one.
      StreamSubscription<AiStreamEvent>? subscription;
      subscription = events.listen(
        (event) {
          if (abandoned()) {
            unawaited(subscription?.cancel());
            if (!finished.isCompleted) finished.complete();
            return;
          }
          // Accumulate BEFORE the done check: the terminal event can carry the
          // last deltas, and dropping them truncates the answer by a word.
          if (event.reasoningDelta.isNotEmpty) {
            reasoning.write(event.reasoningDelta);
          }
          if (event.contentDelta.isNotEmpty) {
            content.write(event.contentDelta);
          }
          final String? reason = event.finishReason;
          if (reason != null && reason.isNotEmpty) finishReason = reason;
          if (event.done) {
            // A provider may keep the socket open after its terminal event;
            // the old `await for` broke out and cancelled it, so do the same.
            unawaited(subscription?.cancel());
            if (!finished.isCompleted) finished.complete();
            return;
          }
          if (event.contentDelta.isNotEmpty) render(done: false);
        },
        onError: (Object error, StackTrace stackTrace) {
          if (error is AiException) {
            aiFailure = error;
          } else {
            otherFailure = error;
          }
          if (!finished.isCompleted) finished.complete();
        },
        onDone: () {
          if (!finished.isCompleted) finished.complete();
        },
        cancelOnError: true,
      );
      _activeStream = subscription;
      _activeStreamDone = finished;
      await finished.future;

      if (!identical(_activeStream, subscription)) {
        // stop() already finalized this turn and released the slot.
        return;
      }
      _activeStream = null;
      _activeStreamDone = null;

      if (aiFailure != null) {
        if (abandoned()) return;
        // A partially streamed answer must not stay in the transcript as if it
        // were complete - retry would send the truncated text to the model.
        if (hasBubble) _dropTrailingAssistant(conversationId);
        _appendErrorTo(
          conversationId,
          aiFailure!.message,
          code: _codeFor(aiFailure!.type),
        );
        await _persistAsync();
        return;
      }

      if (otherFailure != null) {
        if (abandoned()) return;
        if (hasBubble) _dropTrailingAssistant(conversationId);
        _appendErrorTo(
          conversationId,
          AppStrings.unknownError,
          code: ChatErrorCode.unknown,
        );
        await _persistAsync();
        return;
      }

      if (abandoned()) return;

      if (content.toString().trim().isEmpty && reasoning.isNotEmpty) {
        if (hasBubble) _dropTrailingAssistant(conversationId);
        // Reasoning models can burn the whole token budget on reasoning and
        // return an empty answer. That is a budget problem, not a crash.
        _appendErrorTo(
          conversationId,
          AppStrings.reasoningBudgetExhausted,
          code: ChatErrorCode.reasoningBudget,
        );
        await _persistAsync();
        return;
      }

      if (content.toString().trim().isEmpty) {
        if (hasBubble) _dropTrailingAssistant(conversationId);
        _appendErrorTo(
          conversationId,
          AppStrings.unknownError,
          code: ChatErrorCode.unknown,
        );
        await _persistAsync();
        return;
      }

      // Always write the final, complete text: the last render may have been
      // skipped, and the terminal event's deltas were only just accumulated.
      render(done: true);
      await _persistAsync();
    } on AiException catch (error) {
      if (abandoned()) return;
      if (hasBubble) {
        _dropTrailingAssistant(conversationId);
      }
      _appendErrorTo(conversationId, error.message, code: _codeFor(error.type));
      await _persistAsync();
    } catch (_) {
      if (abandoned()) return;
      if (hasBubble) _dropTrailingAssistant(conversationId);
      _appendErrorTo(
        conversationId,
        AppStrings.unknownError,
        code: ChatErrorCode.unknown,
      );
      await _persistAsync();
    }
  }

  /// Applies [messages] to [conversationId], derives its title and re-sorts.
  ///
  /// Takes an explicit id rather than "the active thread": a reply must land in
  /// the thread that asked for it even if the user has switched threads.
  void _updateConversation(
    String conversationId,
    List<Message> messages, {
    ChatStatus? status,
    bool clearError = false,
    bool clearTitle = false,
    bool persist = true,
  }) {
    final nextStatus = status ?? state.status;
    final conversations = state.conversations
        .map((conversation) {
          if (conversation.id != conversationId) return conversation;
          return conversation.copyWith(
            messages: List<Message>.unmodifiable(messages),
            title: clearTitle ? null : Conversation.titleFrom(messages),
            clearTitle: clearTitle,
            updatedAtMs: _nowMs(),
          );
        })
        .toList(growable: false);
    state = ChatState(
      conversations: _sorted(conversations),
      activeId: state.activeId,
      status: nextStatus,
      // Only the request that owns the in-flight slot may release it. A
      // mutation on a DIFFERENT thread must not make the app believe it is
      // idle, or a second concurrent send becomes possible.
      sendingConversationId:
          nextStatus == ChatStatus.sending
              ? conversationId
              : (state.sendingConversationId == conversationId
                  ? null
                  : state.sendingConversationId),
      errorMessage: clearError ? null : state.errorMessage,
    );
    if (persist) _persist();
  }

  /// Maps a provider failure onto the code the UI localizes.
  ChatErrorCode _codeFor(AiErrorType type) => switch (type) {
    AiErrorType.notConfigured => ChatErrorCode.notConfigured,
    AiErrorType.network => ChatErrorCode.network,
    AiErrorType.unauthorized => ChatErrorCode.unauthorized,
    AiErrorType.rateLimited => ChatErrorCode.rateLimited,
    AiErrorType.invalidRequest => ChatErrorCode.invalidRequest,
    AiErrorType.server => ChatErrorCode.server,
    AiErrorType.unknown => ChatErrorCode.unknown,
  };

  /// Removes a partially streamed answer so it is never mistaken for a complete
  /// one - retry would otherwise send the truncated text back to the model.
  void _dropTrailingAssistant(String conversationId) {
    final messages = <Message>[..._messagesOf(conversationId, const [])];
    if (messages.isEmpty) return;
    if (messages.last.role != MessageRole.assistant) return;
    messages.removeLast();
    _updateConversation(conversationId, messages, persist: false);
  }

  void _appendErrorTo(
    String conversationId,
    String message, {
    ChatErrorCode? code,
  }) {
    _updateConversation(conversationId, <Message>[
      ..._messagesOf(conversationId, const <Message>[]),
      Message(
        text: message,
        role: MessageRole.assistant,
        status: MessageStatus.error,
        error: message,
        errorCode: code,
      ),
    ], status: ChatStatus.error);
    state = state.copyWith(errorMessage: message);
  }

  List<Message> _messagesOf(String conversationId, List<Message> fallback) {
    for (final conversation in state.conversations) {
      if (conversation.id == conversationId) return conversation.messages;
    }
    return fallback;
  }

  bool _exists(String conversationId) =>
      state.conversations.any((c) => c.id == conversationId);

  List<AiTurn> _historyFor(List<Message> messages) {
    return messages
        .where((message) => message.status != MessageStatus.error)
        .map(
          (message) => AiTurn(
            role: message.isUser ? 'user' : 'assistant',
            content: message.text,
          ),
        )
        .toList(growable: false);
  }

  Conversation _freshConversation() {
    // The process counter is required: DateTime.now() has millisecond-or-worse
    // resolution on some hosts (Windows in particular), so two threads created
    // in quick succession would otherwise share an id and shadow each other.
    return Conversation(
      id: '${DateTime.now().microsecondsSinceEpoch}-${_idSequence++}',
      messages: const <Message>[],
      updatedAtMs: _nowMs(),
    );
  }

  /// Newest first, so the list order matches what a reload would produce.
  List<Conversation> _sorted(List<Conversation> conversations) {
    final sorted = <Conversation>[...conversations];
    sorted.sort((a, b) => b.updatedAtMs.compareTo(a.updatedAtMs));
    return sorted;
  }

  List<Conversation> _capped(List<Conversation> conversations) {
    if (conversations.length <= _maxConversations) return conversations;
    return conversations.sublist(0, _maxConversations);
  }

  /// Fire-and-forget persistence for synchronous mutations.
  void _persist() {
    unawaited(_persistAsync());
  }

  Future<void> _persistAsync() async {
    final store = ref.read(conversationStoreProvider);
    try {
      await store.saveAll(state.conversations);
      await store.saveActiveId(state.activeId);
    } catch (_) {
      // Losing the write must not take the chat down; the in-memory state
      // is still correct for this session.
    }
  }
}

final chatProvider = NotifierProvider<ChatNotifier, ChatState>(
  ChatNotifier.new,
);

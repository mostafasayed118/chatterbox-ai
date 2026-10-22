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
  bool get isSending => status == ChatStatus.sending;

  /// The ACTIVE thread has a request in flight. Drives the composer spinner:
  /// a request running in another thread must not disable this one.
  bool get isActiveSending => isSending && sendingConversationId == activeId;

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
  int _generation = 0;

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
    if (state.status == ChatStatus.sending) return;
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
    await _request(conversationId, messages, _generation);
  }

  /// Drops the last assistant answer and asks the model again.
  ///
  /// Only the last turn is dropped - a Retry button on a stale error bubble
  /// must not delete a newer answer.
  Future<void> retry() async {
    if (state.status == ChatStatus.sending) return;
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
    await _request(conversationId, messages, _generation);
  }

  /// Empties the active thread.
  void clear() {
    final conversationId = state.activeId;
    if (conversationId == null) return;
    _generation++;
    _updateConversation(
      conversationId,
      const <Message>[],
      status: ChatStatus.idle,
      clearError: true,
      clearTitle: true,
    );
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
    _generation++;
    final remaining = state.conversations.where((c) => c.id != id).toList();
    if (remaining.isEmpty) {
      final fresh = _freshConversation();
      state = ChatState(
        conversations: <Conversation>[fresh],
        activeId: fresh.id,
      );
      _persist();
      return;
    }
    final nextActiveId =
        state.activeId == id ? _sorted(remaining).first.id : state.activeId;
    state = ChatState(
      conversations: _sorted(remaining),
      activeId: nextActiveId,
      status: ChatStatus.idle,
    );
    _persist();
  }

  /// Removes every saved thread and starts over.
  void deleteAllConversations() {
    _generation++;
    final fresh = _freshConversation();
    state = ChatState(conversations: <Conversation>[fresh], activeId: fresh.id);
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

    bool abandoned() => generation != _generation || !_exists(conversationId);

    // Replaces the growing assistant bubble. Persistence is skipped per chunk:
    // a token stream would otherwise write to disk a hundred times a second.
    void render({required bool done}) {
      final current = _messagesOf(conversationId, sent);
      final bubble = Message(
        text: content.toString(),
        role: MessageRole.assistant,
        reasoning: reasoning.isEmpty ? null : reasoning.toString(),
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
      await for (final event in events) {
        if (abandoned()) return;
        if (event.reasoningDelta.isNotEmpty) {
          reasoning.write(event.reasoningDelta);
        }
        if (event.contentDelta.isNotEmpty) {
          content.write(event.contentDelta);
        }
        if (event.done) break;
        if (event.contentDelta.isNotEmpty) render(done: false);
      }

      if (abandoned()) return;

      if (content.toString().trim().isEmpty && reasoning.isNotEmpty) {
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

      if (!hasBubble) {
        if (content.toString().trim().isEmpty) {
          _appendErrorTo(
            conversationId,
            AppStrings.unknownError,
            code: ChatErrorCode.unknown,
          );
        } else {
          render(done: true);
        }
      } else {
        _updateConversation(
          conversationId,
          _messagesOf(conversationId, sent),
          status: ChatStatus.idle,
        );
      }
      await _persistAsync();
    } on AiException catch (error) {
      if (abandoned()) return;
      _appendErrorTo(conversationId, error.message);
      await _persistAsync();
    } catch (_) {
      if (abandoned()) return;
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
      sendingConversationId:
          nextStatus == ChatStatus.sending ? conversationId : null,
      errorMessage: clearError ? null : state.errorMessage,
    );
    if (persist) _persist();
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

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
    this.errorMessage,
  });

  /// All threads, newest first.
  final List<Conversation> conversations;

  /// The thread currently shown.
  final String? activeId;

  final ChatStatus status;
  final String? errorMessage;

  Conversation? get active {
    for (final conversation in conversations) {
      if (conversation.id == activeId) return conversation;
    }
    return null;
  }

  /// Messages of the active thread.
  List<Message> get messages => active?.messages ?? const <Message>[];

  bool get isSending => status == ChatStatus.sending;

  ChatState copyWith({
    List<Conversation>? conversations,
    String? activeId,
    ChatStatus? status,
    String? errorMessage,
    bool clearError = false,
    bool clearActiveId = false,
  }) {
    return ChatState(
      conversations: conversations ?? this.conversations,
      activeId: clearActiveId ? null : (activeId ?? this.activeId),
      status: status ?? this.status,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is ChatState &&
            other.activeId == activeId &&
            other.status == status &&
            other.errorMessage == errorMessage &&
            listEquals(other.conversations, conversations));
  }

  @override
  int get hashCode => Object.hash(
    activeId,
    status,
    errorMessage,
    Object.hashAll(conversations),
  );
}

/// Owns the conversation threads and drives the AI backend.
class ChatNotifier extends Notifier<ChatState> {
  static const int _maxConversations = 100;

  /// Monotonic suffix that keeps ids unique within a process.
  static int _idSequence = 0;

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
    return ChatState(conversations: saved, activeId: activeId);
  }

  /// Sends [text] to the model and appends the outcome.
  ///
  /// Never throws: failures become an error message in the transcript.
  Future<void> send(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    if (state.status == ChatStatus.sending) return;

    final userMessage = Message(text: trimmed, role: MessageRole.user);
    final messages = <Message>[...state.messages, userMessage];
    _replaceActive(messages, status: ChatStatus.sending, clearError: true);
    await _request(messages);
  }

  /// Drops the last assistant answer and asks the model again.
  ///
  /// Only the last turn is dropped - a Retry button on a stale error bubble
  /// must not delete a newer answer.
  Future<void> retry() async {
    if (state.status == ChatStatus.sending) return;
    final messages = <Message>[...state.messages];
    if (messages.isEmpty) return;
    if (messages.last.role == MessageRole.assistant) {
      messages.removeLast();
    }
    _replaceActive(messages, status: ChatStatus.sending, clearError: true);
    await _request(messages);
  }

  /// Empties the active thread.
  void clear() {
    _replaceActive(
      const <Message>[],
      status: ChatStatus.idle,
      clearError: true,
    );
  }

  /// Creates and activates a new empty thread.
  void newConversation() {
    final fresh = _freshConversation();
    final conversations = <Conversation>[fresh, ...state.conversations];
    state = ChatState(
      conversations: _capped(conversations),
      activeId: fresh.id,
      status: ChatStatus.idle,
    );
    _persist();
  }

  /// Activates an existing thread.
  void open(String id) {
    if (state.status == ChatStatus.sending) return;
    if (!state.conversations.any((c) => c.id == id)) return;
    state = state.copyWith(
      activeId: id,
      status: ChatStatus.idle,
      clearError: true,
    );
    _persist();
  }

  /// Deletes a thread. Deleting the active one activates the newest survivor.
  void deleteConversation(String id) {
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
        state.activeId == id ? remaining.first.id : state.activeId;
    state = ChatState(
      conversations: remaining,
      activeId: nextActiveId,
      status: ChatStatus.idle,
    );
    _persist();
  }

  /// Removes every saved thread and starts over.
  void deleteAllConversations() {
    final fresh = _freshConversation();
    state = ChatState(conversations: <Conversation>[fresh], activeId: fresh.id);
    _persist();
  }

  Future<void> _request(List<Message> messages) async {
    final history = _historyFor(messages);
    try {
      final reply = await ref
          .read(aiServiceProvider)
          .complete(
            modelId: ref.read(selectedModelProvider),
            history: history,
            maxTokens: 1024,
          );

      final content = reply.content.trim();
      final reasoning = (reply.reasoning ?? '').trim();
      if (content.isEmpty && reasoning.isNotEmpty) {
        // Reasoning models can burn the whole token budget on reasoning and
        // return an empty answer. That is a budget problem, not a crash.
        _appendError(AppStrings.reasoningBudgetExhausted);
        return;
      }

      _replaceActive(<Message>[
        ...state.messages,
        Message(
          text: reply.content,
          role: MessageRole.assistant,
          reasoning: reply.reasoning,
        ),
      ], status: ChatStatus.idle);
      await _persistAsync();
    } on AiException catch (error) {
      _appendError(error.message);
      await _persistAsync();
    } catch (_) {
      _appendError(AppStrings.unknownError);
      await _persistAsync();
    }
  }

  /// Applies [messages] to the active thread and derives its title.
  void _replaceActive(
    List<Message> messages, {
    ChatStatus? status,
    bool clearError = false,
  }) {
    final activeId = state.activeId;
    final conversations = state.conversations
        .map((conversation) {
          if (conversation.id != activeId) return conversation;
          return conversation.copyWith(
            messages: List<Message>.unmodifiable(messages),
            title: Conversation.titleFrom(messages),
            updatedAtMs: DateTime.now().millisecondsSinceEpoch,
          );
        })
        .toList(growable: false);
    state = ChatState(
      conversations: conversations,
      activeId: activeId,
      status: status ?? state.status,
      errorMessage: clearError ? null : state.errorMessage,
    );
    _persist();
  }

  void _appendError(String message) {
    _replaceActive(<Message>[
      ...state.messages,
      Message(
        text: message,
        role: MessageRole.assistant,
        status: MessageStatus.error,
        error: message,
      ),
    ], status: ChatStatus.error);
    state = state.copyWith(errorMessage: message);
  }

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
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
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

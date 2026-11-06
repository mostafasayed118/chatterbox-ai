import 'package:chat_ai_app/features/chat/domain/entities/chat_state.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/domain/ports/conversation_store.dart';
import 'package:chat_ai_app/features/chat/domain/services/conversation_writer.dart';

/// Ordering, the creation limit and state transitions for the conversation
/// list.
///
/// Owns newest-first ordering and title derivation, so the notifier stays
/// about the request lifecycle. [ConversationWriter] serializes disk writes.
class ConversationService {
  ConversationService(this._store) : _writer = ConversationWriter(_store);

  final ConversationStore _store;
  final ConversationWriter _writer;

  /// Historical creation guidance; not enforced. Threads are never capped, so
  /// a loaded history at or above this number still accepts new threads.
  static const int maxConversations = maxHydratedConversations;

  /// Monotonic suffix that keeps ids unique within this service instance.
  int _idSequence = 0;

  /// Last timestamp handed out. DateTime.now() is millisecond-resolution (and
  /// quantised to ~15 ms on Windows), so two updates would tie and the
  /// newest-first ordering would flake. This clock is strictly increasing.
  int _lastUpdatedAtMs = 0;

  List<Conversation> loadAll() => _store.loadAll();

  String? loadActiveId() => _store.loadActiveId();

  /// Keeps the monotonic clock ahead of anything already on disk.
  void observe(List<Conversation> conversations) {
    for (final conversation in conversations) {
      if (conversation.updatedAtMs > _lastUpdatedAtMs) {
        _lastUpdatedAtMs = conversation.updatedAtMs;
      }
    }
  }

  int nowMs() {
    final now = DateTime.now().millisecondsSinceEpoch;
    final next = now > _lastUpdatedAtMs ? now : _lastUpdatedAtMs + 1;
    _lastUpdatedAtMs = next;
    return next;
  }

  Conversation freshConversation() {
    // The process counter is required: DateTime.now() has millisecond-or-worse
    // resolution on some hosts (Windows in particular), so two threads created
    // in quick succession would otherwise share an id and shadow each other.
    return Conversation(
      id: '${DateTime.now().microsecondsSinceEpoch}-${_idSequence++}',
      messages: const <Message>[],
      updatedAtMs: nowMs(),
    );
  }

  /// Newest first, so the list order matches what a reload would produce.
  List<Conversation> sorted(List<Conversation> conversations) {
    final sorted = <Conversation>[...conversations];
    sorted.sort((a, b) => b.updatedAtMs.compareTo(a.updatedAtMs));
    return sorted;
  }

  /// Builds the first state from disk: every saved thread, with a valid active
  /// id and the clock already ahead of every saved timestamp.
  ChatState loadInitialState() =>
      stateFromSnapshot((conversations: loadAll(), activeId: loadActiveId()));

  /// Builds the first state from a history decoded off the UI isolate.
  ///
  /// Applies the same ordering and active-id rules as [loadInitialState],
  /// including a fresh thread when the snapshot carries nothing. Loading never
  /// truncates: the limit only refuses *new* threads, so an existing history
  /// larger than [maxConversations] is displayed in full.
  ChatState stateFromSnapshot(HydratedConversations snapshot) {
    final saved = sorted(snapshot.conversations);
    if (saved.isEmpty) {
      final fresh = freshConversation();
      return ChatState(
        conversations: <Conversation>[fresh],
        activeId: fresh.id,
      );
    }
    final savedActiveId = snapshot.activeId;
    final activeId =
        saved.any((c) => c.id == savedActiveId)
            ? savedActiveId!
            : saved.first.id;
    observe(saved);
    return ChatState(conversations: saved, activeId: activeId);
  }

  /// Replaces [id]'s messages without touching its title or timestamp.
  ///
  /// Used when older pages are prepended: the thread is not "touched" in the
  /// ordering sense, and no persistence write is needed.
  ChatState replaceMessages(
    ChatState state,
    String id,
    List<Message> messages,
  ) {
    final conversations = <Conversation>[...state.conversations];
    final int index = conversations.indexWhere((c) => c.id == id);
    if (index == -1) return state;
    conversations[index] = conversations[index].copyWith(
      messages: List<Message>.unmodifiable(messages),
    );
    return ChatState(
      conversations: conversations,
      activeId: state.activeId,
      sendingConversationId: state.sendingConversationId,
      notice: state.notice,
    );
  }

  /// Adds or replaces [conversation] and activates it. Never drops an older
  /// thread to make room.
  ChatState withConversation(ChatState state, Conversation conversation) {
    final conversations = sorted(<Conversation>[
      conversation,
      ...state.conversations.where((c) => c.id != conversation.id),
    ]);
    return ChatState(
      conversations: conversations,
      activeId: conversation.id,
      sendingConversationId: state.sendingConversationId,
    );
  }

  /// Removes [id]. Deleting the active thread activates the newest survivor.
  ChatState withoutConversation(ChatState state, String id) {
    final remaining = state.conversations.where((c) => c.id != id).toList();
    if (remaining.isEmpty) {
      final fresh = freshConversation();
      return ChatState(
        conversations: <Conversation>[fresh],
        activeId: fresh.id,
        sendingConversationId: state.sendingConversationId,
      );
    }
    final nextActiveId =
        state.activeId == id ? sorted(remaining).first.id : state.activeId;
    return ChatState(
      conversations: sorted(remaining),
      activeId: nextActiveId,
      sendingConversationId: state.sendingConversationId,
    );
  }

  /// Retitles [conversationId], keeping the thread active and its messages
  /// intact. Returns [state] unchanged when [title] is blank, the thread is
  /// gone, or the trimmed title already matches.
  ///
  /// The timestamp is bumped because the store fingerprints a record by its
  /// `updatedAtMs`; without a newer stamp the rename would look unchanged and
  /// never reach disk. The thread moves to the front to match the order a
  /// reload would produce.
  ChatState renameConversation(
    ChatState state,
    String conversationId,
    String title,
  ) {
    final trimmed = title.trim();
    if (trimmed.isEmpty) return state;
    final index = state.conversations.indexWhere((c) => c.id == conversationId);
    if (index == -1) return state;
    if (state.conversations[index].title == trimmed) return state;
    final updated = state.conversations[index].copyWith(
      title: trimmed,
      updatedAtMs: nowMs(),
    );
    final conversations = <Conversation>[...state.conversations]
      ..removeAt(index);
    conversations.insert(0, updated);
    return ChatState(
      conversations: conversations,
      activeId: state.activeId,
      sendingConversationId: state.sendingConversationId,
    );
  }

  /// Sets or clears the instructions that apply only to [conversationId].
  ///
  /// A blank value clears them. Returns [state] unchanged when the thread is
  /// gone or the normalized value already matches, so a no-op save does not
  /// bump the timestamp or rewrite the record.
  ChatState setSystemPrompt(
    ChatState state,
    String conversationId,
    String? prompt,
  ) {
    final String? normalized = prompt?.trim();
    final String? next =
        normalized == null || normalized.isEmpty ? null : normalized;
    final int index = state.conversations.indexWhere(
      (c) => c.id == conversationId,
    );
    if (index == -1) return state;
    final conversation = state.conversations[index];
    if (conversation.systemPrompt == next) return state;
    final updated = conversation.copyWith(
      systemPrompt: next,
      clearSystemPrompt: next == null,
      updatedAtMs: nowMs(),
    );
    final conversations = <Conversation>[...state.conversations];
    if (index == 0) {
      conversations[0] = updated;
    } else {
      // The record is now the newest one; move it instead of sorting the list.
      conversations
        ..removeAt(index)
        ..insert(0, updated);
    }
    return ChatState(
      conversations: conversations,
      activeId: state.activeId,
      sendingConversationId: state.sendingConversationId,
    );
  }

  /// One empty thread, as after "delete all".
  ChatState restarted() {
    final fresh = freshConversation();
    return ChatState(conversations: <Conversation>[fresh], activeId: fresh.id);
  }

  /// The messages of [conversationId], or an empty list when it no longer
  /// exists.
  List<Message> messagesOf(ChatState state, String conversationId) {
    for (final conversation in state.conversations) {
      if (conversation.id == conversationId) return conversation.messages;
    }
    return const <Message>[];
  }

  bool contains(ChatState state, String conversationId) =>
      state.conversations.any((c) => c.id == conversationId);

  /// Applies [messages] to [conversationId], derives its title and moves the
  /// touched thread to the front.
  ///
  /// Takes an explicit id rather than "the active thread": a reply must land in
  /// the thread that asked for it even if the user has switched threads.
  ///
  /// [rederiveTitle] forces the title to follow the new first user turn even
  /// when a title is already stored. Only editing the first turn needs it: the
  /// stored title was derived from the text that just changed.
  ChatState apply(
    ChatState state,
    String conversationId,
    List<Message> messages, {
    bool claimSending = false,
    bool releaseSending = false,
    bool clearTitle = false,
    bool rederiveTitle = false,
  }) {
    final conversations = <Conversation>[...state.conversations];
    final index = conversations.indexWhere((c) => c.id == conversationId);
    if (index != -1) {
      final conversation = conversations[index];
      final updated = conversation.copyWith(
        messages: List<Message>.unmodifiable(messages),
        // The title only depends on the first user turn. Deriving it once and
        // keeping it avoids a regex pass while an answer streams.
        title:
            clearTitle
                ? null
                : rederiveTitle
                ? Conversation.titleFrom(messages)
                : (conversation.title ?? Conversation.titleFrom(messages)),
        clearTitle: clearTitle,
        updatedAtMs: nowMs(),
      );
      if (index == 0) {
        conversations[0] = updated;
      } else {
        // nowMs() is strictly increasing, so this thread is the newest one;
        // move it in O(C) instead of sorting the whole list per token.
        conversations
          ..removeAt(index)
          ..insert(0, updated);
      }
    }
    final String? sendingConversationId;
    if (claimSending) {
      sendingConversationId = conversationId;
    } else if (releaseSending &&
        state.sendingConversationId == conversationId) {
      sendingConversationId = null;
    } else {
      // Only the request that owns the in-flight slot may release it. A
      // mutation on a DIFFERENT thread must not make the app believe it is
      // idle, or a second concurrent send becomes possible.
      sendingConversationId = state.sendingConversationId;
    }
    return ChatState(
      conversations: conversations,
      activeId: state.activeId,
      sendingConversationId: sendingConversationId,
    );
  }

  /// Delegates to [ConversationWriter.persistAsync]: one full-file write at a
  /// time, with a single queued follow-up for the latest state. Returns false
  /// when the durable write failed.
  Future<bool> persistAsync(ChatSnapshot Function() read) =>
      _writer.persistAsync(read);

  /// Writes only the hydrated conversations, leaving placeholders untouched.
  Future<bool> persistHydrated(ChatSnapshot Function() read) =>
      _writer.persistHydrated(read);

  /// Deletes one persisted thread while flushing the pending hydrated writes.
  Future<bool> deletePersisted(String id, ChatSnapshot Function() read) =>
      _writer.deletePersisted(id, read);

  /// Whether the store can write a subset without treating omissions as deletes.
  bool get supportsPartialWrites => _store is PartialConversationStore;

  /// Registers the writer's one-shot failure notification.
  void setWriteFailureListener(void Function()? listener) {
    _writer.onWriteFailed = listener;
  }

  /// Clears [listener] only when it is still the installed one, so a disposing
  /// notifier cannot silence its replacement.
  void clearWriteFailureListener(void Function() listener) {
    if (identical(_writer.onWriteFailed, listener)) {
      _writer.onWriteFailed = null;
    }
  }

  /// Writes only the active id; the transcripts are left untouched.
  Future<bool> persistActiveId(String? id) => _writer.persistActiveId(id);

  /// Deletes every stored thread, then writes [read]'s fresh snapshot once.
  /// Returns false when any durable step failed.
  Future<bool> clearAll(ChatSnapshot Function() read) => _writer.clearAll(read);
}

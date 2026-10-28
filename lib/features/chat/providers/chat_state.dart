import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:flutter/foundation.dart';

/// Immutable chat state: every saved thread plus the active one.
///
/// The turn status is derived from the data, never stored: a request is
/// identified by [sendingConversationId], and a failure by the last message of
/// the active thread. Two copies of the truth could disagree after the user
/// switches threads.
class ChatState {
  const ChatState({
    this.conversations = const <Conversation>[],
    this.activeId,
    this.sendingConversationId,
  });

  /// All threads, newest first.
  final List<Conversation> conversations;

  /// The thread currently shown.
  final String? activeId;

  /// Which thread the in-flight request belongs to, if any.
  final String? sendingConversationId;

  Conversation? get active {
    for (final conversation in conversations) {
      if (conversation.id == activeId) return conversation;
    }
    return null;
  }

  /// Messages of the active thread.
  List<Message> get messages => active?.messages ?? const <Message>[];

  /// Any request is in flight. Used to refuse a second concurrent send, which
  /// would double-bill the provider. Derived from [sendingConversationId], not
  /// from the last message: clearing or deleting a DIFFERENT thread must not
  /// make the app believe it is idle and accept a second concurrent request.
  bool get isSending => sendingConversationId != null;

  /// The ACTIVE thread has a request in flight. Drives the composer spinner:
  /// a request running in another thread must not disable this one. With no
  /// request at all this is false even when the active id is null.
  bool get isActiveSending =>
      sendingConversationId != null && sendingConversationId == activeId;

  ChatState copyWith({String? activeId, bool clearSending = false}) {
    return ChatState(
      conversations: conversations,
      activeId: activeId ?? this.activeId,
      sendingConversationId: clearSending ? null : sendingConversationId,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is ChatState &&
            other.activeId == activeId &&
            other.sendingConversationId == sendingConversationId &&
            listEquals(other.conversations, conversations));
  }

  @override
  int get hashCode => Object.hash(
    activeId,
    sendingConversationId,
    Object.hashAll(conversations),
  );
}

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ai/ai_providers.dart';
import '../../../core/ai/ai_service.dart';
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

/// Immutable chat state.
class ChatState {
  const ChatState({
    this.messages = const <Message>[],
    this.status = ChatStatus.idle,
    this.errorMessage,
  });

  final List<Message> messages;
  final ChatStatus status;
  final String? errorMessage;

  bool get isSending => status == ChatStatus.sending;

  ChatState copyWith({
    List<Message>? messages,
    ChatStatus? status,
    String? errorMessage,
    bool clearError = false,
  }) {
    return ChatState(
      messages: messages ?? this.messages,
      status: status ?? this.status,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is ChatState &&
            other.status == status &&
            other.errorMessage == errorMessage &&
            listEquals(other.messages, messages));
  }

  @override
  int get hashCode =>
      Object.hash(status, errorMessage, Object.hashAll(messages));
}

/// Owns the conversation and drives the AI backend.
class ChatNotifier extends Notifier<ChatState> {
  @override
  ChatState build() => const ChatState();

  /// Sends [text] to the model and appends the outcome.
  ///
  /// Never throws: failures become an error message in the transcript.
  Future<void> send(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    if (state.status == ChatStatus.sending) return;

    final userMessage = Message(text: trimmed, role: MessageRole.user);
    final messages = <Message>[...state.messages, userMessage];
    state = state.copyWith(
      messages: messages,
      status: ChatStatus.sending,
      clearError: true,
    );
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
    state = state.copyWith(
      messages: messages,
      status: ChatStatus.sending,
      clearError: true,
    );
    await _request(messages);
  }

  /// Removes the whole conversation.
  void clear() => state = const ChatState();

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

      state = state.copyWith(
        messages: <Message>[
          ...state.messages,
          Message(
            text: reply.content,
            role: MessageRole.assistant,
            reasoning: reply.reasoning,
          ),
        ],
        status: ChatStatus.idle,
      );
    } on AiException catch (error) {
      _appendError(error.message);
    } catch (_) {
      _appendError(AppStrings.unknownError);
    }
  }

  void _appendError(String message) {
    state = state.copyWith(
      messages: <Message>[
        ...state.messages,
        Message(
          text: message,
          role: MessageRole.assistant,
          status: MessageStatus.error,
          error: message,
        ),
      ],
      status: ChatStatus.error,
      errorMessage: message,
    );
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
}

final chatProvider = NotifierProvider<ChatNotifier, ChatState>(
  ChatNotifier.new,
);

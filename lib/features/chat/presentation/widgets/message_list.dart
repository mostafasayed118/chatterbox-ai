import 'dart:async';

import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/chat_provider.dart';
import 'package:chat_ai_app/features/chat/domain/entities/chat_state.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/empty_state.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/message_bubble.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/streaming_answer_bubble.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The transcript. Subscribes to the saved messages only: the in-flight answer
/// lives in its own provider so a token never rebuilds this list.
class MessageList extends ConsumerWidget {
  const MessageList({super.key, required this.onPromptSelected});

  final ValueChanged<String> onPromptSelected;

  /// Maps a bubble's key back to its builder index.
  ///
  /// `reverse: true` renders builder index 0 as the streaming slot below the
  /// newest message, so the message at list position [at] lives at index
  /// `messages.length - at`. Returning the index lets Flutter move the existing
  /// element to its new slot on append instead of re-creating every visible
  /// bubble.
  int? _itemIndexForKey(Key key, List<Message> messages) {
    if (key is ValueKey<String> && key.value == 'streaming-answer') return 0;
    if (key is! ObjectKey || key.value is! Message) return null;
    // Identity, not equality: two turns can carry identical text, and
    // indexOf would map both keys to the first equal message.
    final int at = messages.lastIndexWhere(
      (Message message) => identical(message, key.value),
    );
    return at == -1 ? null : messages.length - at;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final messages = ref.watch(
      chatProvider.select((ChatState state) => state.messages),
    );
    // Only the start and end of a request change this, so the transcript does
    // not rebuild per streamed token.
    final isSending = ref.watch(
      chatProvider.select((ChatState state) => state.isSending),
    );

    if (messages.isEmpty) {
      return EmptyState(onPromptSelected: onPromptSelected);
    }
    // Edit belongs to the last user turn and Regenerate to the last answer;
    // after a normal reply those are two different bubbles. Taking the newest
    // message for both made Edit unreachable in every finished thread.
    final int lastUserIndex = messages.lastIndexWhere(
      (Message message) => message.isUser,
    );
    final int lastAssistantIndex = messages.lastIndexWhere(
      (Message message) => !message.isUser,
    );
    return NotificationListener<ScrollNotification>(
      onNotification: (ScrollNotification notification) {
        // reverse:true puts the oldest turn at the top, so the remaining
        // extent is the distance to the older page.
        if (notification.metrics.extentAfter < 200) {
          unawaited(ref.read(chatProvider.notifier).loadEarlier());
        }
        return false;
      },
      child: ListView.builder(
        reverse: true,
        padding: const EdgeInsets.symmetric(vertical: 12),
        // The extra slot at the bottom is the streaming bubble; it shrinks to
        // nothing when no answer is arriving.
        itemCount: messages.length + 1,
        findChildIndexCallback: (Key key) => _itemIndexForKey(key, messages),
        itemBuilder: (context, index) {
          if (index == 0) {
            return const StreamingAnswerBubble(
              key: ValueKey<String>('streaming-answer'),
            );
          }
          // reverse:true renders builder index 0 at the bottom, so the newest
          // message must be taken from the end of the list or it lands
          // off-screen.
          final int messageIndex = messages.length - index;
          final Message message = messages[messageIndex];
          return MessageBubble(
            // Keys by message identity so appended bubbles do not shift the
            // element<->message mapping.
            key: ObjectKey(message),
            message: message,
            isLastAssistant: messageIndex == lastAssistantIndex,
            isLastUser: messageIndex == lastUserIndex,
            // A request in any thread holds the single in-flight slot, so the
            // actions stay disabled until it ends.
            onRegenerate:
                isSending
                    ? null
                    : () => ref.read(chatProvider.notifier).regenerate(),
            onEdit:
                isSending
                    ? null
                    : (String text) =>
                        ref.read(chatProvider.notifier).editLastUserTurn(text),
          );
        },
      ),
    );
  }
}

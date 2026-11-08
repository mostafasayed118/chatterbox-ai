import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/domain/ports/conversation_repository.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/chat_provider.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversation_repository_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The loaded slice of conversation headers, newest first.
final class ConversationsPageState {
  const ConversationsPageState({
    required this.items,
    required this.hasMore,
    required this.total,
    this.loadingMore = false,
  });

  final List<ConversationSummary> items;
  final bool hasMore;
  final int total;
  final bool loadingMore;

  ConversationsPageState copyWith({
    List<ConversationSummary>? items,
    bool? hasMore,
    int? total,
    bool? loadingMore,
  }) {
    return ConversationsPageState(
      items: items ?? this.items,
      hasMore: hasMore ?? this.hasMore,
      total: total ?? this.total,
      loadingMore: loadingMore ?? this.loadingMore,
    );
  }
}

/// Loads the Chats list a page at a time from the encrypted repository.
///
/// The first page is small enough to build quickly; [loadMore] appends the next
/// page as the list nears its end. Search still runs over the in-memory chat
/// state so title/body matching keeps its current behavior.
class ConversationsPageNotifier extends AsyncNotifier<ConversationsPageState> {
  static const int pageSize = 30;

  @override
  Future<ConversationsPageState> build() async {
    final repository = ref.watch(conversationRepositoryOrNullProvider);
    if (repository == null) {
      final conversations = ref.watch(
        chatProvider.select((state) => state.conversations),
      );
      return ConversationsPageState(
        items: <ConversationSummary>[
          for (final conversation in conversations) _summaryOf(conversation),
        ],
        hasMore: false,
        total: conversations.length,
      );
    }
    final page = await repository.loadPage(limit: pageSize);
    return ConversationsPageState(
      items: page.items,
      hasMore: page.hasMore,
      total: page.total,
    );
  }

  /// Appends the next page. Safe to call from a scroll listener.
  Future<void> loadMore() async {
    final repository = ref.read(conversationRepositoryOrNullProvider);
    final current = state.valueOrNull;
    if (repository == null ||
        current == null ||
        !current.hasMore ||
        current.loadingMore) {
      return;
    }

    state = AsyncData(current.copyWith(loadingMore: true));
    try {
      final page = await repository.loadPage(
        limit: pageSize,
        offset: current.items.length,
      );
      final seen = <String>{for (final item in current.items) item.id};
      state = AsyncData(
        current.copyWith(
          items: <ConversationSummary>[
            ...current.items,
            ...page.items.where((item) => !seen.contains(item.id)),
          ],
          hasMore: page.hasMore,
          total: page.total,
          loadingMore: false,
        ),
      );
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
    }
  }

  /// Reloads from the first page after a create, rename or delete.
  Future<void> refresh() async {
    ref.invalidateSelf();
    await future;
  }
}

final conversationsPageProvider =
    AsyncNotifierProvider<ConversationsPageNotifier, ConversationsPageState>(
      ConversationsPageNotifier.new,
    );

ConversationSummary _summaryOf(Conversation conversation) {
  return ConversationSummary(
    id: conversation.id,
    title: conversation.title ?? '',
    updatedAtMs: conversation.updatedAtMs,
    messageCount: conversation.messages.length,
    systemPrompt: conversation.systemPrompt,
  );
}

/// Title and body search through the encrypted repository.
///
/// Used when the Drift repository is installed, where non-active threads are
/// summary placeholders and their bodies are not in memory. The in-memory
/// [ConversationSearchIndex] remains the prefs/web fallback.
final conversationSearchResultsProvider =
    FutureProvider.family<List<Conversation>, String>((ref, query) async {
      final repository = ref.watch(conversationRepositoryOrNullProvider);
      final needle = query.trim();
      if (repository == null || needle.isEmpty) {
        return const <Conversation>[];
      }

      final byId = <String, Conversation>{
        for (final conversation in ref.watch(
          chatProvider.select((state) => state.conversations),
        ))
          conversation.id: conversation,
      };
      final titles = await repository.searchTitles(needle, limit: 50);
      final hits = await repository.searchMessages(needle, limit: 50);

      final seen = <String>{};
      final results = <Conversation>[];
      for (final summary in titles) {
        if (!seen.add(summary.id)) continue;
        results.add(
          byId[summary.id] ??
              Conversation(
                id: summary.id,
                title: summary.title.isEmpty ? null : summary.title,
                updatedAtMs: summary.updatedAtMs,
                messages: const <Message>[],
              ),
        );
      }
      for (final hit in hits) {
        if (!seen.add(hit.conversationId)) continue;
        results.add(
          byId[hit.conversationId] ??
              Conversation(
                id: hit.conversationId,
                title: hit.title.isEmpty ? null : hit.title,
                updatedAtMs: hit.updatedAtMs,
                messages: const <Message>[],
              ),
        );
      }
      results.sort(
        (Conversation a, Conversation b) =>
            b.updatedAtMs.compareTo(a.updatedAtMs),
      );
      return results;
    });

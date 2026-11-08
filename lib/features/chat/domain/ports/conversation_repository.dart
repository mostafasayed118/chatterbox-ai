import '../entities/conversation.dart';
import '../entities/message.dart';

/// A conversation header without its message payload.
final class ConversationSummary {
  const ConversationSummary({
    required this.id,
    required this.title,
    required this.updatedAtMs,
    required this.messageCount,
    this.modelId,
    this.systemPrompt,
  });

  final String id;
  final String title;
  final int updatedAtMs;
  final int messageCount;
  final String? modelId;
  final String? systemPrompt;
}

/// One page of conversation headers, newest first.
final class ConversationPage {
  const ConversationPage({
    required this.items,
    required this.total,
    required this.hasMore,
  });

  final List<ConversationSummary> items;
  final int total;
  final bool hasMore;
}

/// One page of messages, oldest first inside the page.
final class MessagePage {
  const MessagePage({
    required this.items,
    required this.hasMore,
    this.oldestSeq,
  });

  final List<Message> items;
  final bool hasMore;
  final int? oldestSeq;
}

/// A message-text search result.
final class SearchHit {
  const SearchHit({
    required this.conversationId,
    required this.title,
    required this.snippet,
    this.updatedAtMs = 0,
  });

  final String conversationId;
  final String title;
  final String snippet;
  final int updatedAtMs;
}

/// A typed storage failure surfaced to the UI.
final class StorageFailure implements Exception {
  const StorageFailure(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => 'StorageFailure($code): $message';
}

/// Encrypted, paginated conversation persistence.
abstract interface class ConversationRepository {
  Future<ConversationPage> loadPage({int limit = 30, int offset = 0});

  Future<Conversation?> load(String id);

  /// Loads every thread. The legacy UI bridge uses this until the paginated
  /// chat controller lands; new callers should use [loadPage].
  Future<List<Conversation>> loadAll();

  Future<MessagePage> loadMessages(
    String id, {
    int limit = 100,
    int offset = 0,
  });

  Future<MessagePage> loadEarlier(
    String id, {
    required int beforeSeq,
    int limit = 100,
  });

  Future<void> save(Conversation conversation);

  /// Changes only the title and timestamp; the message table is untouched.
  Future<void> rename(String id, String title);

  /// Changes only the per-chat instructions and timestamp; the message table
  /// is untouched. A null or blank prompt clears the instructions.
  Future<void> setSystemPrompt(String id, String? prompt);

  Future<void> appendMessage(String conversationId, Message message);

  Future<void> replaceLastAssistant(String conversationId, Message message);

  Future<void> delete(String id);

  Future<void> clear();

  Future<String?> loadActiveId();

  Future<void> saveActiveId(String? id);

  Future<List<ConversationSummary>> searchTitles(
    String query, {
    int limit = 50,
  });

  Future<List<SearchHit>> searchMessages(String query, {int limit = 50});
}

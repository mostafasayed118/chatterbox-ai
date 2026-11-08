import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/domain/ports/conversation_repository.dart';

/// A repository that serves [total] summaries in pages.
class FakeConversationRepository implements ConversationRepository {
  FakeConversationRepository(this.total);

  final int total;
  int pageCalls = 0;
  final List<Conversation> saved = <Conversation>[];
  final List<String> deleted = <String>[];
  final Map<String, Conversation> stored = <String, Conversation>{};

  List<ConversationSummary> get _all => <ConversationSummary>[
    for (var i = 0; i < total; i++)
      ConversationSummary(
        id: 'c$i',
        title: 'Thread $i',
        updatedAtMs: total - i,
        messageCount: 2,
      ),
  ];

  @override
  Future<ConversationPage> loadPage({int limit = 30, int offset = 0}) async {
    pageCalls++;
    final items = _all;
    final end = (offset + limit).clamp(0, items.length);
    final slice =
        offset >= items.length
            ? const <ConversationSummary>[]
            : items.sublist(offset, end);
    return ConversationPage(
      items: slice,
      total: items.length,
      hasMore: end < items.length,
    );
  }

  @override
  Future<Conversation?> load(String id) async => stored[id];

  @override
  Future<List<Conversation>> loadAll() async => const <Conversation>[];

  @override
  Future<MessagePage> loadMessages(
    String id, {
    int limit = 100,
    int offset = 0,
  }) async => const MessagePage(items: <Message>[], hasMore: false);

  @override
  Future<MessagePage> loadEarlier(
    String id, {
    required int beforeSeq,
    int limit = 100,
  }) async => const MessagePage(items: <Message>[], hasMore: false);

  @override
  Future<void> save(Conversation conversation) async {
    saved.add(conversation);
  }

  @override
  Future<void> rename(String id, String title) async {}

  @override
  Future<void> setSystemPrompt(String id, String? prompt) async {
    instructions[id] = prompt;
  }

  final Map<String, String?> instructions = <String, String?>{};

  @override
  Future<void> appendMessage(String conversationId, Message message) async {}

  @override
  Future<void> replaceLastAssistant(
    String conversationId,
    Message message,
  ) async {}

  @override
  Future<void> delete(String id) async {
    deleted.add(id);
  }

  @override
  Future<void> clear() async {}

  @override
  Future<String?> loadActiveId() async => null;

  @override
  Future<void> saveActiveId(String? id) async {}

  @override
  Future<List<ConversationSummary>> searchTitles(
    String query, {
    int limit = 50,
  }) async {
    final needle = query.toLowerCase();
    return _all
        .where(
          (ConversationSummary s) => s.title.toLowerCase().contains(needle),
        )
        .take(limit)
        .toList(growable: false);
  }

  @override
  Future<List<SearchHit>> searchMessages(String query, {int limit = 50}) async {
    final needle = query.toLowerCase();
    final hits = <SearchHit>[];
    for (final conversation in stored.values) {
      for (final message in conversation.messages) {
        if (!message.text.toLowerCase().contains(needle)) continue;
        hits.add(
          SearchHit(
            conversationId: conversation.id,
            title: conversation.title ?? '',
            snippet: message.text,
            updatedAtMs: conversation.updatedAtMs,
          ),
        );
        if (hits.length >= limit) return hits;
      }
    }
    return hits;
  }
}

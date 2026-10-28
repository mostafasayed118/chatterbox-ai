import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:flutter/foundation.dart';

/// The lowercase search text of one thread, tagged with the timestamp it was
/// built from.
typedef _ConversationHaystack = ({int updatedAtMs, String text});

/// Owns the search corpus behind the conversation list.
///
/// Keeps the lowercase haystacks and the last filter result, so a rebuild does
/// not rescan the whole history. A thread is re-lowercased only when its
/// `updatedAtMs` changes, and threads that disappear are pruned.
class ConversationSearchIndex {
  final Map<String, _ConversationHaystack> _haystacks =
      <String, _ConversationHaystack>{};

  List<Conversation>? _cachedResult;
  List<Conversation>? _cachedSource;
  String? _cachedQuery;

  /// Threads currently retained in the lowercase cache.
  @visibleForTesting
  int get cachedThreads => _haystacks.length;

  /// Filters [conversations] by [query]: case-insensitive title or body match.
  ///
  /// Reuses both the haystacks and the previous result while neither the list
  /// identity nor [query] changed.
  List<Conversation> filter(List<Conversation> conversations, String query) {
    if (identical(_cachedSource, conversations) && _cachedQuery == query) {
      return _cachedResult!;
    }

    final String needle = query.trim().toLowerCase();
    final List<Conversation> filtered;
    if (needle.isEmpty) {
      filtered = conversations;
    } else {
      final matches = <Conversation>[];
      final live = <String>{};
      for (final conversation in conversations) {
        live.add(conversation.id);
        if (_haystackFor(conversation).text.contains(needle)) {
          matches.add(conversation);
        }
      }
      _haystacks.removeWhere((id, _) => !live.contains(id));
      filtered = matches;
    }

    _cachedSource = conversations;
    _cachedQuery = query;
    _cachedResult = filtered;
    return filtered;
  }

  /// The cached haystack for [conversation], rebuilt when its timestamp moved.
  _ConversationHaystack _haystackFor(Conversation conversation) {
    final cached = _haystacks[conversation.id];
    if (cached != null && cached.updatedAtMs == conversation.updatedAtMs) {
      return cached;
    }
    final built = (
      updatedAtMs: conversation.updatedAtMs,
      text: _lowercaseCorpus(conversation),
    );
    _haystacks[conversation.id] = built;
    return built;
  }

  static String _lowercaseCorpus(Conversation conversation) {
    final buffer = StringBuffer(conversation.title ?? '');
    for (final message in conversation.messages) {
      buffer
        ..write('\n')
        ..write(message.text);
    }
    return buffer.toString().toLowerCase();
  }
}

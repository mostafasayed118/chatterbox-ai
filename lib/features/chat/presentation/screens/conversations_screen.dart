import 'dart:async';

import 'package:chat_ai_app/core/presentation/clipboard/clipboard_service.dart';
import 'package:chat_ai_app/core/presentation/layout/app_layout.dart';
import 'package:chat_ai_app/core/ui/feedback.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/domain/ports/conversation_repository.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/chat_provider.dart';
import 'package:chat_ai_app/features/chat/domain/entities/chat_state.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversation_export.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversation_repository_provider.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversation_search.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversations_page_provider.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/conversation_parts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';

/// The saved chat threads, with a title/body search filter.
class ConversationsScreen extends ConsumerStatefulWidget {
  const ConversationsScreen({super.key, this.embedded = false});

  /// Whether the list is a pane inside the tablet shell instead of a route.
  ///
  /// An embedded pane has no Back button and must not pop: opening a thread or
  /// starting a new one only changes the chat beside it.
  final bool embedded;

  @override
  ConsumerState<ConversationsScreen> createState() =>
      _ConversationsScreenState();
}

class _ConversationsScreenState extends ConsumerState<ConversationsScreen> {
  static const Duration _debounceDuration = Duration(milliseconds: 200);

  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;

  /// Drives the next-page load as the list nears its end.
  final ScrollController _scrollController = ScrollController();

  /// What the user has typed right now.
  String _query = '';

  /// The query the filter actually runs on; trails [_query] by the debounce.
  String _debouncedQuery = '';

  /// Per-thread lowercase corpus and the last result, kept off the widget.
  final ConversationSearchIndex _searchIndex = ConversationSearchIndex();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    // Coming back to Chats after a send must show the updated title/time; the
    // page provider caches, so refresh it once the first frame is built.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _refreshPage();
    });
  }

  /// Reloads the paginated list when the encrypted repository is in use.
  ///
  /// The prefs fallback renders the chat state directly, so it needs no page
  /// refresh.
  void _refreshPage() {
    if (ref.read(conversationRepositoryOrNullProvider) == null) return;
    ref.invalidate(conversationsPageProvider);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    if (_scrollController.position.extentAfter < 200) {
      ref.read(conversationsPageProvider.notifier).loadMore();
    }
  }

  void _onQueryChanged(String value) {
    setState(() => _query = value);
    _debounce?.cancel();
    _debounce = Timer(_debounceDuration, () {
      if (!mounted) return;
      setState(() => _debouncedQuery = value);
    });
  }

  Future<void> _confirmDelete(String id) async {
    final bool confirmed = await confirmDeleteConversation(context);
    if (!mounted) return;
    if (confirmed) {
      final bool deleted =
          await ref.read(chatProvider.notifier).deleteConversation(id).done;
      if (!mounted) return;
      final l10n = AppLocalizations.of(context);
      showToast(
        context,
        deleted ? l10n.conversationDeleted : l10n.persistenceFailed,
      );
      _refreshPage();
    }
  }

  Future<void> _rename(Conversation conversation) async {
    final String? title = await showRenameConversationDialog(
      context,
      // The list shows a localized fallback for an untitled thread; that
      // fallback is not a stored title, so the field starts empty. Done stays
      // disabled until the user types, which makes an untouched untitled
      // thread a true no-op instead of saving the placeholder text.
      initialTitle: conversation.title ?? '',
    );
    if (!mounted || title == null) return;
    final bool renamed =
        await ref
            .read(chatProvider.notifier)
            .renameConversation(conversation.id, title)
            .done;
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    showToast(
      context,
      renamed ? l10n.conversationRenamed : l10n.persistenceFailed,
    );
    _refreshPage();
  }

  Future<void> _export(Conversation conversation) async {
    final l10n = AppLocalizations.of(context);
    Conversation full = conversation;
    final repository = ref.read(conversationRepositoryOrNullProvider);
    if (repository != null) {
      // The in-memory copy may be a placeholder or only the newest page; a
      // repository read guarantees the export carries the whole transcript.
      try {
        full = await repository.load(conversation.id) ?? conversation;
      } on Object {
        if (!mounted) return;
        showToast(context, l10n.copyFailed);
        return;
      }
    }
    final String markdown = conversationToMarkdown(
      full,
      fallbackTitle: l10n.conversationUntitled,
    );
    // A throwing platform implementation must not surface as an unhandled
    // async error behind a menu tap; report the failed copy instead.
    final bool copied;
    try {
      copied = await ref.read(clipboardServiceProvider).setText(markdown);
    } on Object {
      if (!mounted) return;
      showToast(context, l10n.copyFailed);
      return;
    }
    if (!mounted) return;
    showToast(context, copied ? l10n.copiedToClipboard : l10n.copyFailed);
  }

  void _clearSearch() {
    _debounce?.cancel();
    _searchController.clear();
    setState(() {
      _query = '';
      _debouncedQuery = '';
    });
  }

  /// Starts a blank thread and returns to it. The app bar and the empty state
  /// share this: both leave the Chats screen for the new conversation.
  void _startNewChat() {
    ref.read(chatProvider.notifier).newConversation();
    _refreshPage();
    if (!widget.embedded) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final conversations = ref.watch(
      chatProvider.select((ChatState state) => state.conversations),
    );
    final activeId = ref.watch(
      chatProvider.select((ChatState state) => state.activeId),
    );
    final locale = Localizations.localeOf(context).toString();
    final alwaysUse24HourFormat = MediaQuery.alwaysUse24HourFormatOf(context);
    final filtered = _searchIndex.filter(conversations, _debouncedQuery);
    final hasQuery = _query.trim().isNotEmpty;
    // The Drift path searches the encrypted repository because unopened
    // threads are summary placeholders; prefs/web keep the in-memory index.
    final searching = _debouncedQuery.trim().isNotEmpty;
    final repository = ref.watch(conversationRepositoryOrNullProvider);
    final Widget listBody;
    if (searching && repository == null) {
      listBody =
          filtered.isEmpty
              ? _ConversationsEmptyState(
                hasQuery: true,
                onNewChat: _startNewChat,
              )
              : _conversationList(
                filtered,
                isActive: activeId,
                locale: locale,
                alwaysUse24HourFormat: alwaysUse24HourFormat,
              );
    } else if (searching) {
      final results = ref.watch(
        conversationSearchResultsProvider(_debouncedQuery),
      );
      listBody = results.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error:
            (Object error, StackTrace stackTrace) => _PageError(
              onRetry:
                  () => ref.invalidate(
                    conversationSearchResultsProvider(_debouncedQuery),
                  ),
            ),
        data: (List<Conversation> rows) {
          if (rows.isEmpty) {
            return _ConversationsEmptyState(
              hasQuery: true,
              onNewChat: _startNewChat,
            );
          }
          return _conversationList(
            rows,
            isActive: activeId,
            locale: locale,
            alwaysUse24HourFormat: alwaysUse24HourFormat,
          );
        },
      );
    } else if (repository == null) {
      // Web and prefs builds have no paginated repository; keep the list
      // synchronous so opening Chats never waits on an async provider.
      listBody =
          conversations.isEmpty
              ? _ConversationsEmptyState(
                hasQuery: false,
                onNewChat: _startNewChat,
              )
              : _conversationList(
                conversations,
                isActive: activeId,
                locale: locale,
                alwaysUse24HourFormat: alwaysUse24HourFormat,
              );
    } else {
      final page = ref.watch(conversationsPageProvider);
      listBody = page.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error:
            (Object error, StackTrace stackTrace) => _PageError(
              onRetry: () => ref.invalidate(conversationsPageProvider),
            ),
        data: (ConversationsPageState value) {
          final byId = <String, Conversation>{
            for (final conversation in conversations)
              conversation.id: conversation,
          };
          final rows = <Conversation>[
            for (final ConversationSummary summary in value.items)
              _conversationFor(summary, byId),
          ];
          if (rows.isEmpty) {
            return _ConversationsEmptyState(
              hasQuery: false,
              onNewChat: _startNewChat,
            );
          }
          return _conversationList(
            rows,
            isActive: activeId,
            locale: locale,
            alwaysUse24HourFormat: alwaysUse24HourFormat,
            hasMore: value.hasMore || value.loadingMore,
            loadingMore: value.loadingMore,
          );
        },
      );
    }

    final Widget body = SafeArea(
      top: false,
      child: ContentWidth(
        maxWidth: AppContentWidth.list,
        child: Column(
          children: <Widget>[
            ConversationSearchField(
              controller: _searchController,
              hasQuery: hasQuery,
              onChanged: _onQueryChanged,
              onClear: _clearSearch,
            ),
            Expanded(child: listBody),
          ],
        ),
      ),
    );

    if (widget.embedded) {
      return Column(
        children: <Widget>[
          _ConversationsPaneHeader(onNewChat: _startNewChat),
          const Divider(height: 1),
          Expanded(child: body),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.conversationsTitle),
        actions: <Widget>[
          IconButton(
            tooltip: l10n.newChat,
            onPressed: _startNewChat,
            icon: const Icon(Icons.add_comment_outlined),
          ),
        ],
      ),
      body: body,
    );
  }

  /// The shared list for both the paginated and the search results.
  Widget _conversationList(
    List<Conversation> rows, {
    required String? isActive,
    required String locale,
    required bool alwaysUse24HourFormat,
    bool hasMore = false,
    bool loadingMore = false,
  }) {
    final int itemCount = rows.length + (hasMore ? 1 : 0);
    return ListView.separated(
      controller: _scrollController,
      itemCount: itemCount,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (BuildContext context, int index) {
        if (index >= rows.length) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Center(
              child:
                  loadingMore
                      ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                      : const SizedBox.shrink(),
            ),
          );
        }
        final conversation = rows[index];
        return ConversationTile(
          conversation: conversation,
          isActive: conversation.id == isActive,
          dateLabel: formatConversationDate(
            locale,
            conversation.updatedAtMs,
            alwaysUse24HourFormat: alwaysUse24HourFormat,
          ),
          onDelete: () => _confirmDelete(conversation.id),
          onRename: () => _rename(conversation),
          onExport: () => _export(conversation),
          onTap: () {
            unawaited(ref.read(chatProvider.notifier).open(conversation.id));
            if (!widget.embedded) Navigator.of(context).pop();
          },
        );
      },
    );
  }

  /// A summary row falls back to the in-memory transcript when one is loaded.
  Conversation _conversationFor(
    ConversationSummary summary,
    Map<String, Conversation> byId,
  ) {
    final existing = byId[summary.id];
    if (existing != null) return existing;
    return Conversation(
      id: summary.id,
      title: summary.title.isEmpty ? null : summary.title,
      updatedAtMs: summary.updatedAtMs,
      messages: const <Message>[],
    );
  }
}

/// The Chats body when the repository could not load a page.
class _PageError extends StatelessWidget {
  const _PageError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Center(
      child: TextButton.icon(
        onPressed: onRetry,
        icon: const Icon(Icons.cloud_off_outlined),
        label: Text(l10n.retry),
      ),
    );
  }
}

/// The Chats body when the list has nothing to show.
///
/// An empty list offers the new-chat action the app bar already exposes; a
/// search with no matches only explains the miss, because starting a new thread
/// would discard the query the user is still refining.
class _ConversationsEmptyState extends StatelessWidget {
  const _ConversationsEmptyState({
    required this.hasQuery,
    required this.onNewChat,
  });

  final bool hasQuery;
  final VoidCallback onNewChat;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              hasQuery ? Icons.search_off : Icons.chat_bubble_outline,
              size: 40,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text(
              hasQuery ? l10n.noSearchResults : l10n.noConversations,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
            if (!hasQuery) ...<Widget>[
              const SizedBox(height: 16),
              TextButton.icon(
                onPressed: onNewChat,
                icon: const Icon(Icons.add_comment_outlined),
                label: Text(l10n.newChat),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The header of the list when it is the master pane of the tablet shell.
///
/// Mirrors the chat app bar's 56dp band and carries the top inset itself, so
/// both panes start on the same line.
class _ConversationsPaneHeader extends StatelessWidget {
  const _ConversationsPaneHeader({required this.onNewChat});

  final VoidCallback onNewChat;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Material(
      color: Theme.of(context).colorScheme.surface,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 4, 4, 4),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  l10n.conversationsTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              IconButton(
                tooltip: l10n.newChat,
                onPressed: onNewChat,
                icon: const Icon(Icons.add_comment_outlined),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

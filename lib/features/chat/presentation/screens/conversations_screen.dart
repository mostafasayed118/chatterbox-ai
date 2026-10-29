import 'dart:async';

import 'package:chat_ai_app/core/presentation/clipboard/clipboard_service.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/chat_provider.dart';
import 'package:chat_ai_app/features/chat/domain/entities/chat_state.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversation_export.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversation_search.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/conversation_parts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';

/// The saved chat threads, with a title/body search filter.
class ConversationsScreen extends ConsumerStatefulWidget {
  const ConversationsScreen({super.key});

  @override
  ConsumerState<ConversationsScreen> createState() =>
      _ConversationsScreenState();
}

class _ConversationsScreenState extends ConsumerState<ConversationsScreen> {
  static const Duration _debounceDuration = Duration(milliseconds: 200);

  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;

  /// What the user has typed right now.
  String _query = '';

  /// The query the filter actually runs on; trails [_query] by the debounce.
  String _debouncedQuery = '';

  /// Per-thread lowercase corpus and the last result, kept off the widget.
  final ConversationSearchIndex _searchIndex = ConversationSearchIndex();

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    setState(() => _query = value);
    _debounce?.cancel();
    _debounce = Timer(_debounceDuration, () {
      if (!mounted) return;
      setState(() => _debouncedQuery = value);
    });
  }

  Future<void> _confirmDelete(BuildContext context, String id) async {
    final bool confirmed = await confirmDeleteConversation(context);
    if (!mounted) return;
    if (confirmed) {
      await ref.read(chatProvider.notifier).deleteConversation(id).done;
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
    await ref
        .read(chatProvider.notifier)
        .renameConversation(conversation.id, title)
        .done;
  }

  Future<void> _export(Conversation conversation) async {
    final l10n = AppLocalizations.of(context);
    final String markdown = conversationToMarkdown(
      conversation,
      fallbackTitle: l10n.conversationUntitled,
    );
    // A throwing platform implementation must not surface as an unhandled
    // async error behind a menu tap; report the failed copy instead.
    final bool copied;
    try {
      copied = await ref.read(clipboardServiceProvider).setText(markdown);
    } on Object {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.copyFailed)));
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(copied ? l10n.copiedToClipboard : l10n.copyFailed),
      ),
    );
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
    Navigator.of(context).pop();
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
      body: SafeArea(
        top: false,
        child: Column(
          children: <Widget>[
            ConversationSearchField(
              controller: _searchController,
              hasQuery: hasQuery,
              onChanged: _onQueryChanged,
              onClear: _clearSearch,
            ),
            Expanded(
              child:
                  filtered.isEmpty
                      ? _ConversationsEmptyState(
                        hasQuery: hasQuery,
                        onNewChat: _startNewChat,
                      )
                      : ListView.separated(
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final conversation = filtered[index];
                          return ConversationTile(
                            conversation: conversation,
                            isActive: conversation.id == activeId,
                            dateLabel: formatConversationDate(
                              locale,
                              conversation.updatedAtMs,
                              alwaysUse24HourFormat: alwaysUse24HourFormat,
                            ),
                            onDelete:
                                () => _confirmDelete(context, conversation.id),
                            onRename: () => _rename(conversation),
                            onExport: () => _export(conversation),
                            onTap: () {
                              ref
                                  .read(chatProvider.notifier)
                                  .open(conversation.id);
                              Navigator.of(context).pop();
                            },
                          );
                        },
                      ),
            ),
          ],
        ),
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

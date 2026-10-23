import 'package:chat_ai_app/core/storage/conversation.dart';
import 'package:chat_ai_app/core/utils/app_colors.dart';
import 'package:chat_ai_app/features/chat_gemini/providers/chat_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';

/// The saved chat threads, with a title/body search filter.
class ConversationsScreen extends ConsumerStatefulWidget {
  const ConversationsScreen({super.key});

  @override
  ConsumerState<ConversationsScreen> createState() =>
      _ConversationsScreenState();
}

class _ConversationsScreenState extends ConsumerState<ConversationsScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _confirmDelete(BuildContext context, String id) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final l10n = AppLocalizations.of(dialogContext);
        return AlertDialog(
          content: Text(l10n.deleteConversationConfirm),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(l10n.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(l10n.deleteConversation),
            ),
          ],
        );
      },
    );
    if (confirmed ?? false) {
      ref.read(chatProvider.notifier).deleteConversation(id);
    }
  }

  bool _matches(Conversation conversation, String query) {
    if ((conversation.title ?? '').toLowerCase().contains(query)) return true;
    for (final message in conversation.messages) {
      if (message.text.toLowerCase().contains(query)) return true;
    }
    return false;
  }

  List<Conversation> _filtered(List<Conversation> conversations) {
    final String query = _query.trim().toLowerCase();
    if (query.isEmpty) return conversations;
    return <Conversation>[
      for (final conversation in conversations)
        if (_matches(conversation, query)) conversation,
    ];
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() => _query = '');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(chatProvider);
    final locale = Localizations.localeOf(context).toString();
    final dateFormat = DateFormat.MMMd(locale).add_Hm();
    final filtered = _filtered(state.conversations);
    final hasQuery = _query.trim().isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.conversationsTitle),
        actions: <Widget>[
          IconButton(
            tooltip: l10n.newChat,
            onPressed: () {
              ref.read(chatProvider.notifier).newConversation();
              Navigator.of(context).pop();
            },
            icon: const Icon(Icons.add_comment_outlined),
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: TextField(
              controller: _searchController,
              onChanged: (value) => setState(() => _query = value),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: l10n.searchConversations,
                prefixIcon: const Icon(Icons.search),
                suffixIcon:
                    hasQuery
                        ? IconButton(
                          tooltip:
                              MaterialLocalizations.of(
                                context,
                              ).closeButtonTooltip,
                          onPressed: _clearSearch,
                          icon: const Icon(Icons.close),
                        )
                        : null,
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
          Expanded(
            child:
                filtered.isEmpty
                    ? Center(
                      child: Text(
                        hasQuery ? l10n.noSearchResults : l10n.noConversations,
                      ),
                    )
                    : ListView.separated(
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final conversation = filtered[index];
                        final isActive = conversation.id == state.activeId;
                        return ListTile(
                          selected: isActive,
                          leading: Icon(
                            Icons.chat_bubble_outline,
                            color:
                                isActive
                                    ? AppColors.primaryColor
                                    : AppColors.greyLightColor,
                          ),
                          title: Text(
                            conversation.title ?? l10n.conversationUntitled,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            dateFormat.format(
                              DateTime.fromMillisecondsSinceEpoch(
                                conversation.updatedAtMs,
                              ),
                            ),
                          ),
                          trailing: IconButton(
                            tooltip: l10n.deleteConversation,
                            onPressed:
                                () => _confirmDelete(context, conversation.id),
                            icon: const Icon(
                              Icons.delete_outline,
                              color: AppColors.redColor,
                            ),
                          ),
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
    );
  }
}

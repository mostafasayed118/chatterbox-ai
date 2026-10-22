import 'package:chat_ai_app/core/utils/app_colors.dart';
import 'package:chat_ai_app/features/chat_gemini/providers/chat_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';

/// The saved chat threads.
class ConversationsScreen extends ConsumerWidget {
  const ConversationsScreen({super.key});

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    String id,
  ) async {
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(chatProvider);
    final locale = Localizations.localeOf(context).toString();
    final dateFormat = DateFormat.MMMd(locale).add_Hm();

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
      body:
          state.conversations.isEmpty
              ? Center(child: Text(l10n.noConversations))
              : ListView.separated(
                itemCount: state.conversations.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final conversation = state.conversations[index];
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
                          () => _confirmDelete(context, ref, conversation.id),
                      icon: const Icon(
                        Icons.delete_outline,
                        color: AppColors.redColor,
                      ),
                    ),
                    onTap: () {
                      ref.read(chatProvider.notifier).open(conversation.id);
                      Navigator.of(context).pop();
                    },
                  );
                },
              ),
    );
  }
}

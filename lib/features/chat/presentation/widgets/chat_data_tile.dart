import 'package:chat_ai_app/features/chat/presentation/providers/chat_provider.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Destructive chat-data action for the settings screen. Owned by the chat
/// feature so settings never reaches into the chat notifier directly.
class ChatDataTile extends ConsumerWidget {
  const ChatDataTile({super.key});

  Future<void> _confirmAndClear(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final dialogL10n = AppLocalizations.of(dialogContext);
        return AlertDialog(
          title: Text(dialogL10n.deleteAllChatsConfirmTitle),
          content: Text(dialogL10n.deleteAllChatsConfirmBody),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(dialogL10n.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(dialogContext).colorScheme.error,
              ),
              child: Text(dialogL10n.deleteAllChatsConfirm),
            ),
          ],
        );
      },
    );
    if (!context.mounted) return;
    if (confirmed ?? false) {
      await ref.read(chatProvider.notifier).deleteAllConversations();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Reporting lives at the app root now, so this action cannot double-report
    // while a chat screen is still mounted below it.
    final ThemeData theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // The tile owns the rule that introduces it in the settings list.
        const Divider(height: 32),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: () => _confirmAndClear(context, ref),
            style: TextButton.styleFrom(
              foregroundColor: theme.colorScheme.error,
            ),
            icon: const Icon(Icons.delete_outline),
            label: Text(AppLocalizations.of(context).settingsClearAllChats),
          ),
        ),
      ],
    );
  }
}

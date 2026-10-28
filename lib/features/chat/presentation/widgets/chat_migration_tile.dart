import 'package:chat_ai_app/features/chat/domain/ports/conversation_store.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/conversation_providers.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Settings tile that retries encrypting the saved chats.
///
/// Owned by the chat feature so settings never reaches into the chat providers
/// or store; the composition root injects it into the settings header.
class ChatMigrationTile extends ConsumerStatefulWidget {
  const ChatMigrationTile({super.key});

  @override
  ConsumerState<ChatMigrationTile> createState() => _ChatMigrationTileState();
}

class _ChatMigrationTileState extends ConsumerState<ChatMigrationTile> {
  bool _retrying = false;

  Future<void> _retry() async {
    if (_retrying) return;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ConversationMigrationStatusNotifier status = ref.read(
      conversationMigrationFailedProvider.notifier,
    );
    final ConversationStore store = ref.read(conversationStoreProvider);
    setState(() => _retrying = true);
    bool migrated;
    try {
      migrated = await store.migrateToEncrypted();
    } on Object {
      migrated = false;
    }
    status.report(!migrated);
    if (!mounted) return;
    setState(() => _retrying = false);
    if (!migrated) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.persistenceFailed)));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(conversationMigrationFailedProvider)) {
      return const SizedBox.shrink();
    }
    final AppLocalizations l10n = AppLocalizations.of(context);
    // The banner owns the gap that used to follow it in the settings list, so
    // the hidden state leaves no stray 16px hole above the API-key section.
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: _EncryptionMigrationBanner(
        message: l10n.settingsEncryptionMigrationFailed,
        retryLabel: l10n.retry,
        retrying: _retrying,
        onRetry: _retry,
      ),
    );
  }
}

/// Warns that saved chats are still waiting to be encrypted.
class _EncryptionMigrationBanner extends StatelessWidget {
  const _EncryptionMigrationBanner({
    required this.message,
    required this.retryLabel,
    required this.onRetry,
    required this.retrying,
  });

  final String message;
  final String retryLabel;
  final VoidCallback onRetry;
  final bool retrying;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Color foreground = theme.colorScheme.onErrorContainer;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Icon(Icons.lock_outline, color: foreground),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  message,
                  style: theme.textTheme.bodySmall?.copyWith(color: foreground),
                ),
              ),
            ],
          ),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton(
              onPressed: retrying ? null : onRetry,
              style: TextButton.styleFrom(foregroundColor: foreground),
              child: Text(retryLabel),
            ),
          ),
        ],
      ),
    );
  }
}

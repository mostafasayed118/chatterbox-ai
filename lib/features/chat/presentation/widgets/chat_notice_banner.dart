import 'package:chat_ai_app/features/chat/domain/entities/chat_notice.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/chat_provider.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Watches the current notice and renders [ChatNoticeView] when one exists.
class ChatNoticeBanner extends ConsumerWidget {
  const ChatNoticeBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notice = ref.watch(chatProvider.select((state) => state.notice));
    if (notice == null) return const SizedBox.shrink();
    return ChatNoticeView(
      notice: notice,
      onDismiss: () => ref.read(chatProvider.notifier).dismissNotice(),
    );
  }
}

/// The presentational banner; kept separate so widget tests do not need the
/// whole chat notifier.
class ChatNoticeView extends StatelessWidget {
  const ChatNoticeView({
    super.key,
    required this.notice,
    required this.onDismiss,
  });

  final ChatNotice notice;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final text = switch (notice.kind) {
      ChatNoticeKind.contextTrimmed => l10n.chatContextTrimmed(
        notice.droppedCount,
      ),
      ChatNoticeKind.contentFilter => l10n.chatContentFiltered,
      ChatNoticeKind.retrying => l10n.chatRetrying,
    };
    return Material(
      color: theme.colorScheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(12, 4, 4, 4),
        child: Row(
          children: <Widget>[
            Icon(
              Icons.info_outline,
              size: 18,
              color: theme.colorScheme.onSecondaryContainer,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSecondaryContainer,
                ),
              ),
            ),
            IconButton(
              tooltip: l10n.cancel,
              onPressed: onDismiss,
              icon: Icon(
                Icons.close,
                size: 18,
                color: theme.colorScheme.onSecondaryContainer,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

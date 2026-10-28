import 'package:chat_ai_app/features/chat/presentation/providers/chat_provider.dart';
import 'package:chat_ai_app/features/chat/domain/entities/chat_state.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Watches only the global send flag, so the retry control does not make every
/// bubble rebuild on every streamed token.
class RetryButton extends ConsumerWidget {
  const RetryButton({super.key, required this.foreground});

  final Color foreground;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final isSending = ref.watch(
      chatProvider.select((ChatState state) => state.isSending),
    );
    return TextButton.icon(
      // Retry must not look enabled while another request holds the single
      // in-flight slot.
      onPressed:
          isSending ? null : () => ref.read(chatProvider.notifier).retry(),
      icon: const Icon(Icons.refresh, size: 16),
      label: Text(l10n.retry),
      style: TextButton.styleFrom(foregroundColor: foreground),
    );
  }
}

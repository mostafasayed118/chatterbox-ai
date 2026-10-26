import 'package:chat_ai_app/core/services/clipboard_service.dart';
import 'package:chat_ai_app/core/theme/app_theme.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Shared shell for a message bubble: alignment, width, margin, padding and
/// tail radius. [outgoing] puts the tail on the trailing edge.
class AnswerBubbleFrame extends StatelessWidget {
  const AnswerBubbleFrame({
    super.key,
    required this.outgoing,
    required this.background,
    required this.child,
  });

  final bool outgoing;
  final Color background;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Align(
      // Directional so the outgoing bubble sits on the trailing edge in both
      // LTR and RTL, and the tail mirrors with the text direction.
      alignment:
          outgoing
              ? AlignmentDirectional.centerEnd
              : AlignmentDirectional.centerStart,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 320),
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadiusDirectional.only(
            topStart: const Radius.circular(20),
            topEnd: const Radius.circular(20),
            bottomStart: Radius.circular(outgoing ? 20 : 0),
            bottomEnd: Radius.circular(outgoing ? 0 : 20),
          ),
        ),
        child: child,
      ),
    );
  }
}

/// Copies an answer to the clipboard and confirms the copy.
class CopyAnswerButton extends ConsumerWidget {
  const CopyAnswerButton({
    super.key,
    required this.text,
    required this.foreground,
  });

  final String text;
  final Color foreground;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Align(
      alignment: AlignmentDirectional.centerEnd,
      child: IconButton(
        tooltip: l10n.copyMessage,
        // 48x48 minimum tap target (house rule).
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        onPressed: () async {
          final bool copied;
          try {
            copied = await ref.read(clipboardServiceProvider).setText(text);
          } on Object {
            // A misbehaving platform implementation must not leave an
            // unhandled async error behind a tap handler.
            return;
          }
          if (!copied || !context.mounted) return;
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(l10n.copiedToClipboard)));
        },
        icon: Icon(
          Icons.copy_rounded,
          size: 16,
          color: foreground.withValues(alpha: 0.6),
        ),
      ),
    );
  }
}

/// Reasoning trace shown above an assistant answer.
class ReasoningPanel extends StatelessWidget {
  const ReasoningPanel({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // Both app themes register ChatPalette.
    final palette = Theme.of(context).extension<ChatPalette>()!;
    return Container(
      decoration: BoxDecoration(
        color: palette.reasoningSurface,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            l10n.thinking,
            style: TextStyle(
              fontSize: FontSize.micro,
              fontWeight: FontWeight.w700,
              color: palette.onReasoningSurfaceMuted,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            text,
            style: TextStyle(
              fontSize: FontSize.tiny,
              fontStyle: FontStyle.italic,
              color: palette.onReasoningSurface.withValues(alpha: 0.75),
            ),
          ),
        ],
      ),
    );
  }
}

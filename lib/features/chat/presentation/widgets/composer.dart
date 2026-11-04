import 'package:chat_ai_app/core/ai/presentation/providers/advanced_settings_provider.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart'
    show kMaxMessageChars;
import 'package:chat_ai_app/core/presentation/theme/app_theme.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/chat_provider.dart';
import 'package:chat_ai_app/features/chat/domain/entities/chat_state.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Hard cap on a single message, so a pasted novel cannot be sent.
const int kMaxComposerChars = kMaxMessageChars;

/// Clears the transcript only after the user confirms: the empty state was
/// reachable from one mis-tap on the trash icon.
Future<void> _confirmClear(BuildContext context, WidgetRef ref) async {
  final l10n = AppLocalizations.of(context);
  final confirmed = await showDialog<bool>(
    context: context,
    builder:
        (dialogContext) => AlertDialog(
          title: Text(l10n.clearConversationConfirmTitle),
          content: Text(l10n.clearConversationConfirmBody),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(l10n.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(dialogContext).colorScheme.error,
              ),
              child: Text(l10n.clearConversation),
            ),
          ],
        ),
  );
  if (confirmed != true || !context.mounted) return;
  ref.read(chatProvider.notifier).clear();
}

/// Text field plus clear, stop and send controls.
class Composer extends ConsumerWidget {
  const Composer({super.key, required this.controller, required this.onSend});

  final TextEditingController controller;
  final Future<void> Function() onSend;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Both app themes register ChatPalette.
    final palette = Theme.of(context).extension<ChatPalette>()!;
    final isSending = ref.watch(
      chatProvider.select((ChatState state) => state.isSending),
    );
    final isActiveSending = ref.watch(
      chatProvider.select((ChatState state) => state.isActiveSending),
    );
    final hasMessages = ref.watch(
      chatProvider.select((ChatState state) => state.messages.isNotEmpty),
    );
    final maxChars =
        ref.watch(advancedSettingsProvider).value?.maxInputChars ??
        kMaxMessageChars;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(30),
            color: palette.inputSurface,
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: palette.composerShadow,
                blurRadius: 12,
                spreadRadius: 0,
              ),
            ],
          ),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Expanded(
                child: _ComposerField(
                  controller: controller,
                  onSend: onSend,
                  maxChars: maxChars,
                ),
              ),
              _ComposerActions(
                hasMessages: hasMessages,
                isSending: isSending,
                isActiveSending: isActiveSending,
                onSend: onSend,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ComposerField extends StatelessWidget {
  const _ComposerField({
    required this.controller,
    required this.onSend,
    required this.maxChars,
  });

  final TextEditingController controller;
  final Future<void> Function() onSend;
  final int maxChars;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final palette = Theme.of(context).extension<ChatPalette>()!;
    return Semantics(
      label: l10n.messageInput,
      child: TextField(
        controller: controller,
        minLines: 1,
        maxLines: 5,
        maxLength: maxChars,
        maxLengthEnforcement: MaxLengthEnforcement.enforced,
        textInputAction: TextInputAction.send,
        onSubmitted: (_) => onSend(),
        style: TextStyle(
          color: palette.onInputSurface,
          fontSize: FontSize.regular,
        ),
        decoration: InputDecoration(
          hintText: l10n.messageHint,
          // The hint must stay on one line: a wrapped hint used to clip.
          hintMaxLines: 1,
          hintStyle: TextStyle(
            color: palette.onInputSurfaceMuted,
            fontSize: FontSize.regular,
          ),
          filled: false,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 14),
          counterText: '',
        ),
      ),
    );
  }
}

class _ComposerActions extends ConsumerWidget {
  const _ComposerActions({
    required this.hasMessages,
    required this.isSending,
    required this.isActiveSending,
    required this.onSend,
  });

  final bool hasMessages;
  final bool isSending;
  final bool isActiveSending;
  final Future<void> Function() onSend;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    // The single global request may belong to another thread. The composer
    // must then say so: a disabled button with a bright send arrow reads as a
    // frozen app.
    final bool backgroundSending = isSending && !isActiveSending;

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: <Widget>[
        Semantics(
          label: l10n.clearConversation,
          child: IconButton(
            tooltip: l10n.clearConversation,
            onPressed: hasMessages ? () => _confirmClear(context, ref) : null,
            // Red only when the action is available; the disabled tint
            // otherwise so an empty thread does not advertise a red control.
            icon: Icon(
              Icons.cleaning_services_rounded,
              color: hasMessages ? colors.error : null,
            ),
          ),
        ),
        if (isActiveSending)
          Semantics(
            label: l10n.stopGenerating,
            child: IconButton(
              tooltip: l10n.stopGenerating,
              // 48x48 minimum tap target (house rule).
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              onPressed: () => ref.read(chatProvider.notifier).stop(),
              icon: Icon(Icons.stop_circle_outlined, color: colors.primary),
            ),
          ),
        Semantics(
          label:
              backgroundSending
                  ? l10n.generatingInAnotherChat
                  : l10n.sendMessage,
          child: IconButton(
            tooltip:
                backgroundSending
                    ? l10n.generatingInAnotherChat
                    : l10n.sendMessage,
            onPressed: isSending ? null : () => onSend(),
            icon:
                isActiveSending
                    ? SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          colors.primary,
                        ),
                      ),
                    )
                    : Icon(
                      Icons.send,
                      // Leaving the colour to the button lets the disabled
                      // (background-request) state dim the arrow.
                      color: backgroundSending ? null : colors.primary,
                    ),
          ),
        ),
      ],
    );
  }
}

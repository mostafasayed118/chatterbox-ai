import 'package:chat_ai_app/core/ai/presentation/providers/advanced_settings_provider.dart';
import 'package:chat_ai_app/core/routing/routes.dart';
import 'package:chat_ai_app/core/ui/feedback.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/composer.dart'
    show kMaxComposerChars;
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Shared compact icon action used under the newest turn.
///
/// Null [onPressed] disables the action, which is how the bubble shows that
/// another request holds the single in-flight slot.
class _MessageAction extends StatelessWidget {
  const _MessageAction({
    required this.tooltip,
    required this.icon,
    required this.foreground,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final Color foreground;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      // 48x48 minimum tap target (house rule).
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      onPressed: onPressed,
      icon: Icon(
        icon,
        size: 16,
        color: foreground.withValues(alpha: onPressed == null ? 0.3 : 0.6),
      ),
    );
  }
}

/// Re-asks the model for the newest answer.
class RegenerateButton extends StatelessWidget {
  const RegenerateButton({super.key, required this.foreground, this.onPressed});

  final Color foreground;

  /// Null while another request is in flight.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return _MessageAction(
      tooltip: AppLocalizations.of(context).regenerate,
      // Deliberately not Icons.refresh: that glyph identifies the retry action
      // and existing UI tests distinguish the two.
      icon: Icons.autorenew_rounded,
      foreground: foreground,
      onPressed: onPressed,
    );
  }
}

/// Opens Settings for the errors the user can actually fix there.
class OpenSettingsButton extends StatelessWidget {
  const OpenSettingsButton({super.key, required this.foreground});

  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: () => Navigator.of(context).pushNamed(AppRoutes.settings),
      icon: const Icon(Icons.settings_outlined, size: 16),
      label: Text(AppLocalizations.of(context).openSettings),
      style: TextButton.styleFrom(
        foregroundColor: foreground,
        // 48x48 minimum tap target (house rule).
        minimumSize: const Size(48, 48),
      ),
    );
  }
}

/// Opens the edit dialog for the newest user turn and submits the new text.
class EditMessageButton extends ConsumerWidget {
  const EditMessageButton({
    super.key,
    required this.text,
    required this.foreground,
    required this.onSubmit,
  });

  final String text;
  final Color foreground;

  /// Called with the trimmed replacement text.
  final ValueChanged<String> onSubmit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final maxChars =
        ref.watch(advancedSettingsProvider).value?.maxInputChars ??
        kMaxComposerChars;
    return _MessageAction(
      tooltip: AppLocalizations.of(context).editMessage,
      icon: Icons.edit_rounded,
      foreground: foreground,
      onPressed: () async {
        final String? edited = await showDialog<String>(
          context: context,
          builder:
              (BuildContext _) =>
                  _EditMessageDialog(initialText: text, maxChars: maxChars),
        );
        if (edited == null) return;
        onSubmit(edited);
        if (context.mounted) {
          showToast(context, AppLocalizations.of(context).messageUpdated);
        }
      },
    );
  }
}

class _EditMessageDialog extends StatefulWidget {
  const _EditMessageDialog({required this.initialText, required this.maxChars});

  final String initialText;
  final int maxChars;

  @override
  State<_EditMessageDialog> createState() => _EditMessageDialogState();
}

class _EditMessageDialogState extends State<_EditMessageDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialText,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final String edited = _controller.text.trim();
    // The field enforces the cap, but a controller set programmatically must
    // not be able to submit an over-long replacement either.
    if (edited.isEmpty || edited.length > widget.maxChars) return;
    Navigator.of(context).pop(edited);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.editMessage),
      content: TextField(
        controller: _controller,
        autofocus: true,
        minLines: 1,
        maxLines: 5,
        // The same hard cap as the composer: editing must not accept text the
        // composer itself would refuse.
        maxLength: widget.maxChars,
        maxLengthEnforcement: MaxLengthEnforcement.enforced,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
        decoration: InputDecoration(
          hintText: l10n.messageInput,
          counterText: '',
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _controller,
          builder:
              (BuildContext context, TextEditingValue value, Widget? _) =>
                  TextButton(
                    onPressed: value.text.trim().isEmpty ? null : _submit,
                    child: Text(l10n.done),
                  ),
        ),
      ],
    );
  }
}

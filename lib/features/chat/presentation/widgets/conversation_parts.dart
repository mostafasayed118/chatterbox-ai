import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// Reused across rebuilds: constructing a [DateFormat] per build is wasteful
/// and identical for a given locale and clock setting.
final Map<({String locale, bool always24}), DateFormat> _dateFormats =
    <({String locale, bool always24}), DateFormat>{};

/// Formats [updatedAtMs] as a date plus a 12- or 24-hour time.
///
/// A non-positive timestamp is corrupt data, not 1970: the caller renders no
/// date at all instead of a fake epoch.
String formatConversationDate(
  String locale,
  int updatedAtMs, {
  required bool alwaysUse24HourFormat,
}) {
  if (updatedAtMs <= 0) return '';
  final format = _dateFormats.putIfAbsent(
    (locale: locale, always24: alwaysUse24HourFormat),
    () {
      final date = DateFormat.MMMd(locale);
      return alwaysUse24HourFormat ? date.add_Hm() : date.add_jm();
    },
  );
  return format.format(DateTime.fromMillisecondsSinceEpoch(updatedAtMs));
}

/// Asks the user to confirm deleting a saved thread.
Future<bool> confirmDeleteConversation(BuildContext context) async {
  final l10n = AppLocalizations.of(context);
  final confirmed = await showDialog<bool>(
    context: context,
    builder:
        (dialogContext) => AlertDialog(
          title: Text(l10n.deleteConversation),
          content: Text(l10n.deleteConversationConfirm),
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
              child: Text(l10n.deleteConversation),
            ),
          ],
        ),
  );
  return confirmed ?? false;
}

/// Asks for a new title for a saved thread, prefilled with [initialTitle].
/// Returns the trimmed title, or null when the user cancels.
Future<String?> showRenameConversationDialog(
  BuildContext context, {
  required String initialTitle,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _RenameConversationDialog(initialTitle: initialTitle),
  );
}

class _RenameConversationDialog extends StatefulWidget {
  const _RenameConversationDialog({required this.initialTitle});

  final String initialTitle;

  @override
  State<_RenameConversationDialog> createState() =>
      _RenameConversationDialogState();
}

class _RenameConversationDialogState extends State<_RenameConversationDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialTitle,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final title = _controller.text.trim();
    if (title.isEmpty) return;
    Navigator.of(context).pop(title);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.renameConversation),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
        decoration: InputDecoration(labelText: l10n.conversationTitleLabel),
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

/// Search field above the saved-thread list.
class ConversationSearchField extends StatelessWidget {
  const ConversationSearchField({
    super.key,
    required this.controller,
    required this.hasQuery,
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final bool hasQuery;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: l10n.searchConversations,
          prefixIcon: const Icon(Icons.search),
          suffixIcon:
              hasQuery
                  ? IconButton(
                    tooltip:
                        MaterialLocalizations.of(context).closeButtonTooltip,
                    onPressed: onClear,
                    icon: const Icon(Icons.close),
                  )
                  : null,
          isDense: true,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );
  }
}

/// One saved thread in the conversations list.
class ConversationTile extends StatelessWidget {
  const ConversationTile({
    super.key,
    required this.conversation,
    required this.isActive,
    required this.dateLabel,
    required this.onDelete,
    required this.onRename,
    required this.onExport,
    required this.onTap,
  });

  final Conversation conversation;
  final bool isActive;
  final String dateLabel;
  final VoidCallback onDelete;
  final VoidCallback onRename;
  final VoidCallback onExport;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return ListTile(
      selected: isActive,
      // A selected row reads as a filled row, not a blue heading: the fill
      // carries the state and the title keeps the normal ink.
      selectedTileColor: colors.secondaryContainer,
      selectedColor: colors.onSurface,
      leading: Icon(
        Icons.chat_bubble_outline,
        color: isActive ? colors.primary : colors.onSurfaceVariant,
      ),
      title: Text(
        conversation.title ?? l10n.conversationUntitled,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      // The date is secondary ink on purpose: `selectedColor` would otherwise
      // repaint it as body copy.
      subtitle:
          dateLabel.isEmpty
              ? null
              : Text(
                dateLabel,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
      trailing: PopupMenuButton<_ConversationAction>(
        tooltip: MaterialLocalizations.of(context).showMenuTooltip,
        onSelected: (action) {
          switch (action) {
            case _ConversationAction.rename:
              onRename();
            case _ConversationAction.export:
              onExport();
            case _ConversationAction.delete:
              onDelete();
          }
        },
        itemBuilder:
            (context) => <PopupMenuEntry<_ConversationAction>>[
              PopupMenuItem<_ConversationAction>(
                value: _ConversationAction.rename,
                child: _ConversationMenuItem(
                  icon: Icons.edit_outlined,
                  label: l10n.renameConversation,
                ),
              ),
              PopupMenuItem<_ConversationAction>(
                value: _ConversationAction.export,
                child: _ConversationMenuItem(
                  icon: Icons.copy_all_outlined,
                  label: l10n.exportConversation,
                ),
              ),
              PopupMenuItem<_ConversationAction>(
                value: _ConversationAction.delete,
                child: _ConversationMenuItem(
                  icon: Icons.delete_outline,
                  label: l10n.deleteConversation,
                  color: colors.error,
                ),
              ),
            ],
      ),
      onTap: onTap,
    );
  }
}

enum _ConversationAction { rename, export, delete }

class _ConversationMenuItem extends StatelessWidget {
  const _ConversationMenuItem({
    required this.icon,
    required this.label,
    this.color,
  });

  final IconData icon;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Icon(icon, size: 20, color: color),
        const SizedBox(width: 12),
        Flexible(child: Text(label, style: TextStyle(color: color))),
      ],
    );
  }
}

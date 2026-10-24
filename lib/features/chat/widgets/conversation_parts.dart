import 'package:chat_ai_app/core/storage/conversation.dart';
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
        ),
  );
  return confirmed ?? false;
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
    required this.onTap,
  });

  final Conversation conversation;
  final bool isActive;
  final String dateLabel;
  final VoidCallback onDelete;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    return ListTile(
      selected: isActive,
      leading: Icon(
        Icons.chat_bubble_outline,
        color: isActive ? colors.primary : colors.onSurfaceVariant,
      ),
      title: Text(
        conversation.title ?? l10n.conversationUntitled,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: dateLabel.isEmpty ? null : Text(dateLabel),
      trailing: IconButton(
        tooltip: l10n.deleteConversation,
        onPressed: onDelete,
        icon: Icon(Icons.delete_outline, color: colors.error),
      ),
      onTap: onTap,
    );
  }
}

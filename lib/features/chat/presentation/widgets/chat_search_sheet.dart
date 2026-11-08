import 'package:chat_ai_app/core/presentation/layout/app_layout.dart';
import 'package:chat_ai_app/core/presentation/theme/app_theme.dart';
import 'package:chat_ai_app/core/ui/feedback.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/message_search.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Opens search over the messages currently loaded for the active chat.
Future<void> showChatSearchSheet(BuildContext context, List<Message> messages) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: AppContentWidth.sheet),
    builder:
        (BuildContext sheetContext) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
          ),
          child: FractionallySizedBox(
            heightFactor: sheetHeightFactor(sheetContext, standard: 0.8),
            child: ChatSearchSheet(messages: messages),
          ),
        ),
  );
}

/// Searches the loaded transcript and opens a full message on tap.
class ChatSearchSheet extends StatefulWidget {
  const ChatSearchSheet({super.key, required this.messages});

  final List<Message> messages;

  @override
  State<ChatSearchSheet> createState() => _ChatSearchSheetState();
}

class _ChatSearchSheetState extends State<ChatSearchSheet> {
  final TextEditingController _controller = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final List<MessageMatch> matches = searchMessages(widget.messages, _query);
    final bool querying = _query.trim().isNotEmpty;
    return SafeArea(
      // One scroll surface for the field and the matches: a landscape phone
      // with the keyboard open can leave less height than the header alone,
      // and a fixed column overflowed there.
      child: CustomScrollView(
        slivers: <Widget>[
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            sliver: SliverList.list(
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        l10n.searchInChat,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    IconButton(
                      tooltip: l10n.cancel,
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                TextField(
                  controller: _controller,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: l10n.searchInChatHint,
                    prefixIcon: const Icon(Icons.search),
                    border: const OutlineInputBorder(),
                  ),
                  onChanged: (String value) => setState(() => _query = value),
                ),
                if (querying) ...<Widget>[
                  const SizedBox(height: 6),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          '${matches.length} ${l10n.searchMatches}',
                          style: TextStyle(
                            fontSize: FontSize.micro,
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      Text(
                        l10n.searchLoadedOnly,
                        style: TextStyle(
                          fontSize: FontSize.micro,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 8),
              ],
            ),
          ),
          if (querying)
            if (matches.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(child: Text(l10n.searchNoMatches)),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverList.separated(
                  itemCount: matches.length,
                  separatorBuilder:
                      (BuildContext _, int _) => const Divider(height: 1),
                  itemBuilder: (BuildContext context, int index) {
                    final MessageMatch match = matches[index];
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        match.message.isUser
                            ? Icons.person_outline
                            : Icons.smart_toy_outlined,
                      ),
                      title: Text(
                        match.snippet,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        match.message.isUser ? l10n.youSaid : l10n.aiSaid,
                      ),
                      onTap:
                          () => showDialog<void>(
                            context: context,
                            builder:
                                (BuildContext _) =>
                                    _MessageDialog(message: match.message),
                          ),
                    );
                  },
                ),
              ),
          const SliverToBoxAdapter(child: SizedBox(height: 8)),
        ],
      ),
    );
  }
}

class _MessageDialog extends StatelessWidget {
  const _MessageDialog({required this.message});

  final Message message;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(message.isUser ? l10n.youSaid : l10n.aiSaid),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(child: SelectableText(message.text)),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () async {
            try {
              await Clipboard.setData(ClipboardData(text: message.text));
            } on Object {
              return;
            }
            if (!context.mounted) return;
            showToast(context, l10n.copiedToClipboard);
          },
          child: Text(l10n.copyMessage),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.done),
        ),
      ],
    );
  }
}

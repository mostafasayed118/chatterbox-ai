import 'package:chat_ai_app/core/routing/routes.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/chat_provider.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/model_picker.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/status_chip.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Title, new-chat/navigation actions and the model/status row.
class HomeAppBar extends ConsumerWidget implements PreferredSizeWidget {
  const HomeAppBar({
    super.key,
    this.onPrompts,
    this.onSearch,
    this.onInstructions,
    this.showConversationsAction = true,
  });

  /// Opens the saved-prompt library; omitted in tests that only render the bar.
  final VoidCallback? onPrompts;

  /// Opens search over the loaded transcript.
  final VoidCallback? onSearch;

  /// Opens the per-chat instructions editor.
  final VoidCallback? onInstructions;

  /// Whether to offer the Chats action. The tablet shell renders the list next
  /// to the chat, so the action would only duplicate the visible pane.
  final bool showConversationsAction;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight + 46);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;

    return AppBar(
      automaticallyImplyLeading: false,
      // The name is the brand on this screen. A 32dp logo plus its 10dp gap
      // ate 42dp of the title slot, which at 360dp left the 20/w700 name
      // ellipsised in both locales; the launcher icon and onboarding already
      // carry the mark.
      title: Text(
        l10n.homeTitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(
          context,
        ).textTheme.titleLarge!.copyWith(color: colors.onSurface),
      ),
      actions: <Widget>[
        if (onSearch != null)
          IconButton(
            tooltip: l10n.searchInChat,
            onPressed: onSearch,
            icon: const Icon(Icons.search),
          ),
        if (onPrompts != null || onInstructions != null)
          PopupMenuButton<_HomeMenuAction>(
            tooltip: l10n.moreActions,
            onSelected: (_HomeMenuAction action) {
              switch (action) {
                case _HomeMenuAction.prompts:
                  onPrompts?.call();
                case _HomeMenuAction.instructions:
                  onInstructions?.call();
              }
            },
            itemBuilder:
                (BuildContext context) => <PopupMenuEntry<_HomeMenuAction>>[
                  if (onPrompts != null)
                    PopupMenuItem<_HomeMenuAction>(
                      value: _HomeMenuAction.prompts,
                      child: Text(l10n.promptLibrary),
                    ),
                  if (onInstructions != null)
                    PopupMenuItem<_HomeMenuAction>(
                      value: _HomeMenuAction.instructions,
                      child: Text(l10n.chatInstructions),
                    ),
                ],
            icon: Badge(
              isLabelVisible:
                  onInstructions != null &&
                  ref.watch(
                        chatProvider.select(
                          (state) => state.active?.systemPrompt != null,
                        ),
                      ) ==
                      true,
              child: const Icon(Icons.more_vert),
            ),
          ),
        IconButton(
          tooltip: l10n.newChat,
          onPressed: () => ref.read(chatProvider.notifier).newConversation(),
          icon: const Icon(Icons.add_comment_outlined),
        ),
        if (showConversationsAction)
          IconButton(
            tooltip: l10n.conversationsTitle,
            onPressed:
                () => Navigator.of(context).pushNamed(AppRoutes.conversations),
            icon: const Icon(Icons.history),
          ),
        IconButton(
          tooltip: l10n.settingsTitle,
          onPressed: () => Navigator.of(context).pushNamed(AppRoutes.settings),
          icon: const Icon(Icons.settings_outlined),
        ),
      ],
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(46),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Row(
            children: <Widget>[
              const Icon(Icons.smart_toy_outlined, size: 16),
              const SizedBox(width: 6),
              // The picker caps itself at 150; the Expanded slot keeps the
              // status chip pinned right without letting a 2.0 text scale
              // overflow the 46px row.
              const Expanded(
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: ModelPicker(),
                ),
              ),
              // The chip may use at most the same kModelPickerMaxWidth budget
              // as the picker. Bounding it is what lets the label ellipsize
              // instead of pushing the row past the 46px band at large text
              // scales.
              ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: kModelPickerMaxWidth,
                ),
                child: const StatusChip(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Entries of the app bar's overflow menu.
enum _HomeMenuAction { prompts, instructions }

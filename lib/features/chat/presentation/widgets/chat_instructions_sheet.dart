import 'package:chat_ai_app/core/presentation/layout/app_layout.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/chat_provider.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What happened when the per-chat instructions sheet closed.
enum ChatInstructionsResult { saved, cleared, failed }

/// Opens the editor for the active thread's own instructions.
Future<ChatInstructionsResult?> showChatInstructionsSheet(
  BuildContext context,
) {
  return showModalBottomSheet<ChatInstructionsResult>(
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
          child: const ChatInstructionsSheet(),
        ),
  );
}

/// Edits the instructions sent only with the active conversation.
class ChatInstructionsSheet extends ConsumerStatefulWidget {
  const ChatInstructionsSheet({super.key});

  @override
  ConsumerState<ChatInstructionsSheet> createState() =>
      _ChatInstructionsSheetState();
}

class _ChatInstructionsSheetState extends ConsumerState<ChatInstructionsSheet> {
  late final TextEditingController _controller;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: ref.read(chatProvider).active?.systemPrompt ?? '',
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _apply({required ChatInstructionsResult success}) async {
    if (_saving) return;
    setState(() => _saving = true);
    final bool hadStored = ref.read(chatProvider).active?.systemPrompt != null;
    final bool saved =
        await ref
            .read(chatProvider.notifier)
            .setConversationInstructions(_controller.text)
            .done;
    if (!mounted) return;
    final ChatInstructionsResult outcome =
        !saved
            ? ChatInstructionsResult.failed
            : (_controller.text.trim().isEmpty && hadStored
                ? ChatInstructionsResult.cleared
                : success);
    Navigator.of(context).pop(outcome);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final bool hasStored =
        ref.watch(chatProvider.select((state) => state.active?.systemPrompt)) !=
        null;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    l10n.chatInstructions,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: l10n.cancel,
                  onPressed: _saving ? null : () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            Text(
              l10n.chatInstructionsHelp,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _controller,
              autofocus: true,
              minLines: 4,
              maxLines: 8,
              textInputAction: TextInputAction.newline,
              decoration: InputDecoration(
                hintText: l10n.chatInstructionsHint,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                if (hasStored)
                  TextButton(
                    onPressed:
                        _saving
                            ? null
                            : () {
                              _controller.clear();
                              _apply(success: ChatInstructionsResult.cleared);
                            },
                    child: Text(l10n.chatInstructionsClear),
                  ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed:
                      _saving
                          ? null
                          : () => _apply(success: ChatInstructionsResult.saved),
                  child: Text(l10n.settingsSave),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

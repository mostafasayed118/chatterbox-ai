import 'package:chat_ai_app/core/presentation/layout/app_layout.dart';
import 'package:chat_ai_app/core/ui/feedback.dart';
import 'package:chat_ai_app/features/chat/domain/entities/prompt_template.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/prompt_library_provider.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/prompt_insert.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Opens the saved-prompt library above the current chat.
Future<void> showPromptLibrarySheet(
  BuildContext context, {
  required TextEditingController controller,
}) {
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
            heightFactor: sheetHeightFactor(sheetContext, standard: 0.7),
            child: PromptLibrarySheet(controller: controller),
          ),
        ),
  );
}

/// Lists reusable prompts and lets one be inserted at the composer caret.
class PromptLibrarySheet extends ConsumerWidget {
  const PromptLibrarySheet({super.key, required this.controller});

  final TextEditingController controller;

  Future<void> _saveCurrent(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final String draft = controller.text.trim();
    if (draft.isEmpty) {
      showToast(context, l10n.promptNeedText);
      return;
    }
    final result = await _editPrompt(context, initialBody: draft);
    if (result == null || !context.mounted) return;
    final bool saved = await ref
        .read(promptLibraryProvider.notifier)
        .save(title: result.title, body: result.body);
    if (!context.mounted) return;
    showToast(context, saved ? l10n.promptSaved : l10n.persistenceFailed);
  }

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref,
    PromptTemplate prompt,
  ) async {
    final l10n = AppLocalizations.of(context);
    final result = await _editPrompt(
      context,
      initialTitle: prompt.title,
      initialBody: prompt.body,
    );
    if (result == null || !context.mounted) return;
    final bool saved = await ref
        .read(promptLibraryProvider.notifier)
        .save(id: prompt.id, title: result.title, body: result.body);
    if (!context.mounted) return;
    showToast(context, saved ? l10n.promptSaved : l10n.persistenceFailed);
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    PromptTemplate prompt,
  ) async {
    final l10n = AppLocalizations.of(context);
    final bool removed = await ref
        .read(promptLibraryProvider.notifier)
        .remove(prompt.id);
    if (!context.mounted) return;
    showToast(context, removed ? l10n.promptDeleted : l10n.persistenceFailed);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final List<PromptTemplate> prompts = ref.watch(promptLibraryProvider);
    final bool hasDraft = controller.text.trim().isNotEmpty;

    return SafeArea(
      // One scroll surface for the actions and the list: a short window (or
      // an open keyboard) must scroll instead of overflowing.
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
                        l10n.promptLibrary,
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
                if (hasDraft) ...<Widget>[
                  const SizedBox(height: 4),
                  FilledButton.tonalIcon(
                    onPressed: () => _saveCurrent(context, ref),
                    icon: const Icon(Icons.bookmark_add_outlined),
                    label: Text(l10n.promptSaveCurrent),
                  ),
                ],
                const SizedBox(height: 8),
              ],
            ),
          ),
          if (prompts.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    l10n.promptLibraryEmpty,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverList.separated(
                itemCount: prompts.length,
                separatorBuilder:
                    (BuildContext _, int _) => const Divider(height: 1),
                itemBuilder: (BuildContext context, int index) {
                  final PromptTemplate prompt = prompts[index];
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      prompt.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      prompt.body,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: () {
                      insertPrompt(controller, prompt.body);
                      Navigator.of(context).pop();
                    },
                    trailing: PopupMenuButton<String>(
                      tooltip: l10n.promptUse,
                      onSelected: (String action) {
                        if (action == 'edit') {
                          _edit(context, ref, prompt);
                        } else if (action == 'delete') {
                          _delete(context, ref, prompt);
                        }
                      },
                      itemBuilder:
                          (BuildContext _) => <PopupMenuEntry<String>>[
                            PopupMenuItem<String>(
                              value: 'edit',
                              child: Text(l10n.promptEdit),
                            ),
                            PopupMenuItem<String>(
                              value: 'delete',
                              child: Text(l10n.promptDelete),
                            ),
                          ],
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

typedef _PromptDraft = ({String title, String body});

Future<_PromptDraft?> _editPrompt(
  BuildContext context, {
  String initialTitle = '',
  String initialBody = '',
}) async {
  final l10n = AppLocalizations.of(context);
  final titleController = TextEditingController(text: initialTitle);
  final bodyController = TextEditingController(text: initialBody);
  try {
    return await showDialog<_PromptDraft>(
      context: context,
      builder:
          (BuildContext dialogContext) => AlertDialog(
            title: Text(
              initialTitle.isEmpty ? l10n.promptSaveCurrent : l10n.promptEdit,
            ),
            content: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  TextField(
                    controller: titleController,
                    autofocus: initialTitle.isEmpty,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      labelText: l10n.promptTitleLabel,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: bodyController,
                    minLines: 3,
                    maxLines: 8,
                    decoration: InputDecoration(
                      labelText: l10n.promptBodyLabel,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(l10n.cancel),
              ),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: titleController,
                builder:
                    (BuildContext _, TextEditingValue title, Widget? _) =>
                        ValueListenableBuilder<TextEditingValue>(
                          valueListenable: bodyController,
                          builder:
                              (
                                BuildContext _,
                                TextEditingValue body,
                                Widget? _,
                              ) => TextButton(
                                onPressed:
                                    title.text.trim().isEmpty ||
                                            body.text.trim().isEmpty
                                        ? null
                                        : () =>
                                            Navigator.of(dialogContext).pop((
                                              title: title.text.trim(),
                                              body: body.text.trim(),
                                            )),
                                child: Text(l10n.done),
                              ),
                        ),
              ),
            ],
          ),
    );
  } finally {
    titleController.dispose();
    bodyController.dispose();
  }
}

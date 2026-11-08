import 'package:chat_ai_app/core/presentation/layout/app_layout.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/chat_provider.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/draft_attachment_provider.dart';
import 'package:chat_ai_app/features/chat/domain/entities/draft_attachment.dart';
import 'package:chat_ai_app/core/ui/feedback.dart';
import 'package:chat_ai_app/features/chat/presentation/screens/conversations_screen.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/chat_instructions_sheet.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/chat_notice_banner.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/chat_search_sheet.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/composer.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/home_app_bar.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/message_list.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/prompt_library_sheet.dart';
import 'package:chat_ai_app/features/chat/presentation/widgets/usage_meter_bar.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The chat screen: app bar, transcript and composer.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _controller.text;
    if (text.trim().isEmpty) return;
    final List<DraftEntry> entries = ref.read(draftAttachmentsProvider);
    // A failed or still-preparing file must stop the send, never be dropped.
    if (entries.any((DraftEntry entry) => !entry.isReady)) return;
    // Bail out BEFORE clearing the field: a submit while a request is in
    // flight must not silently destroy what the user typed.
    if (ref.read(chatProvider).isSending) return;
    final DraftAttachmentsNotifier draftsNotifier = ref.read(
      draftAttachmentsProvider.notifier,
    );
    _controller.clear();
    final Future<void> sending = ref
        .read(chatProvider.notifier)
        .send(
          text,
          attachments: <NormalizedAttachment>[
            for (final DraftEntry entry in entries) entry.result!,
          ],
        );
    // The chips belong to this send; clear them before waiting for the answer.
    draftsNotifier.clear(deleteBlobs: false);
    await sending;
  }

  void _usePrompt(String prompt) {
    _controller.text = prompt;
    _controller.selection = TextSelection.collapsed(offset: prompt.length);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    // No watch here: the app bar, transcript and composer each subscribe to
    // exactly the slice of chat state they render.
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool split = constraints.maxWidth >= AppBreakpoints.medium;
        final Widget chat = _buildChat(
          context,
          showConversationsAction: !split,
        );
        if (!split) return chat;
        return Scaffold(
          // The chat pane owns the keyboard inset. Letting this outer scaffold
          // shrink as well would subtract the keyboard height twice.
          resizeToAvoidBottomInset: false,
          body: Row(
            children: <Widget>[
              const SizedBox(
                key: Key('conversations-pane'),
                width: AppContentWidth.listPane,
                child: ConversationsScreen(embedded: true),
              ),
              const VerticalDivider(width: 1),
              Expanded(
                child: KeyedSubtree(key: const Key('chat-pane'), child: chat),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildChat(
    BuildContext context, {
    required bool showConversationsAction,
  }) {
    return Scaffold(
      appBar: HomeAppBar(
        showConversationsAction: showConversationsAction,
        onPrompts:
            () => showPromptLibrarySheet(context, controller: _controller),
        onSearch:
            () => showChatSearchSheet(context, ref.read(chatProvider).messages),
        onInstructions: () async {
          final l10n = AppLocalizations.of(context);
          final ChatInstructionsResult? result =
              await showChatInstructionsSheet(context);
          if (result == null || !context.mounted) return;
          showToast(context, switch (result) {
            ChatInstructionsResult.saved => l10n.chatInstructionsSaved,
            ChatInstructionsResult.cleared => l10n.chatInstructionsCleared,
            ChatInstructionsResult.failed => l10n.persistenceFailed,
          });
        },
      ),
      body: SafeArea(
        // The app bar carries the top inset and the composer carries the
        // bottom one; this layer only keeps the transcript clear of a
        // landscape cutout on the left or right edge.
        top: false,
        bottom: false,
        child: ContentWidth(
          maxWidth: AppContentWidth.chat,
          child: Column(
            children: <Widget>[
              Expanded(child: MessageList(onPromptSelected: _usePrompt)),
              const ChatNoticeBanner(),
              const UsageMeterBar(),
              Composer(controller: _controller, onSend: _send),
            ],
          ),
        ),
      ),
    );
  }
}

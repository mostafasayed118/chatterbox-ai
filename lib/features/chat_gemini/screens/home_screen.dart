import 'package:chat_ai_app/core/ai/ai_providers.dart';
import 'package:chat_ai_app/core/theme/theme_notifier.dart';
import 'package:chat_ai_app/core/utils/app_assets.dart';
import 'package:chat_ai_app/core/utils/app_colors.dart';
import 'package:chat_ai_app/features/chat_gemini/model/message.dart';
import 'package:chat_ai_app/features/chat_gemini/providers/chat_provider.dart';
import 'package:chat_ai_app/features/chat_gemini/widgets/code_block.dart';
import 'package:chat_ai_app/features/chat_gemini/widgets/model_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:chat_ai_app/l10n/generated/app_localizations.dart';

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
    // Bail out BEFORE clearing the field: a submit while a request is in
    // flight must not silently destroy what the user typed.
    if (ref.read(chatProvider).isSending) return;
    _controller.clear();
    await ref.read(chatProvider.notifier).send(text);
  }

  void _usePrompt(String prompt) {
    _controller.text = prompt;
    _controller.selection = TextSelection.collapsed(offset: prompt.length);
    setState(() {});
  }

  void _openSettings() {
    try {
      Navigator.of(context).pushNamed('/settings');
    } catch (_) {
      // The route is registered by the app shell; a bare widget test may not
      // register it. Swallowing keeps the screen usable in that case.
    }
  }

  void _openConversations() {
    try {
      Navigator.of(context).pushNamed('/conversations');
    } catch (_) {
      // Same reasoning as _openSettings.
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final chat = ref.watch(chatProvider);
    final themeMode = ref.watch(themeProvider);
    final isDark = switch (themeMode) {
      ThemeMode.dark => true,
      ThemeMode.light => false,
      ThemeMode.system =>
        MediaQuery.platformBrightnessOf(context) == Brightness.dark,
    };
    final surface =
        isDark ? AppColors.inputSurfaceDark : AppColors.inputSurfaceLight;
    final onSurface =
        isDark ? AppColors.onInputSurfaceDark : AppColors.onInputSurfaceLight;

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Row(
          children: <Widget>[
            Image.asset(AppAssets.icon, height: 32),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                l10n.homeTitle,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyLarge!.copyWith(
                  fontSize: 20,
                  color: AppColors.primaryColor,
                ),
              ),
            ),
          ],
        ),
        actions: <Widget>[
          IconButton(
            tooltip: l10n.conversationsTitle,
            onPressed: _openConversations,
            icon: const Icon(Icons.history),
          ),
          Semantics(
            label: l10n.toggleDarkMode,
            child: IconButton(
              tooltip: l10n.toggleDarkMode,
              onPressed: () => ref.read(themeProvider.notifier).toggleTheme(),
              icon: Icon(
                isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
              ),
            ),
          ),
          IconButton(
            tooltip: l10n.settingsTitle,
            onPressed: _openSettings,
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
                const ModelPicker(),
                const Spacer(),
                _StatusChip(connected: ref.watch(aiModelsProvider).hasValue),
              ],
            ),
          ),
        ),
      ),
      body: Column(
        children: <Widget>[
          Expanded(
            child:
                chat.messages.isEmpty
                    ? _EmptyState(onPromptSelected: _usePrompt)
                    : ListView.builder(
                      reverse: true,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      itemCount: chat.messages.length,
                      itemBuilder: (context, index) {
                        // reverse:true renders builder index 0 at the bottom,
                        // so the newest message must be taken from the end of
                        // the list or it lands off-screen.
                        final message =
                            chat.messages[chat.messages.length - 1 - index];
                        return _MessageBubble(
                          message: message,
                          isLast: index == 0,
                          streaming: index == 0 && chat.isActiveSending,
                        );
                      },
                    ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(30),
                  color: surface,
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: AppColors.greyLightColor.withValues(alpha: 0.2),
                      blurRadius: 7,
                      spreadRadius: 5,
                    ),
                  ],
                ),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    Expanded(
                      child: Semantics(
                        label: l10n.messageInput,
                        child: TextField(
                          controller: _controller,
                          minLines: 1,
                          maxLines: 5,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _send(),
                          style: TextStyle(color: onSurface, fontSize: 15),
                          decoration: InputDecoration(
                            hintText: l10n.messageHint,
                            hintStyle: TextStyle(
                              color:
                                  isDark
                                      ? AppColors.onInputSurfaceDarkMuted
                                      : AppColors.greyLightColor,
                              fontSize: 15,
                            ),
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 14,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Semantics(
                      label: l10n.clearConversation,
                      child: IconButton(
                        tooltip: l10n.clearConversation,
                        onPressed:
                            chat.messages.isEmpty
                                ? null
                                : ref.read(chatProvider.notifier).clear,
                        icon: const Icon(
                          Icons.cleaning_services_rounded,
                          color: AppColors.redColor,
                        ),
                      ),
                    ),
                    if (chat.isActiveSending)
                      Semantics(
                        label: l10n.stopGenerating,
                        child: IconButton(
                          tooltip: l10n.stopGenerating,
                          // 48x48 minimum tap target (house rule).
                          constraints: const BoxConstraints(
                            minWidth: 48,
                            minHeight: 48,
                          ),
                          onPressed:
                              () => ref.read(chatProvider.notifier).stop(),
                          icon: const Icon(
                            Icons.stop_circle_outlined,
                            color: AppColors.primaryColor,
                          ),
                        ),
                      ),
                    Semantics(
                      label: l10n.sendMessage,
                      child: IconButton(
                        tooltip: l10n.sendMessage,
                        onPressed: chat.isSending ? null : () => _send(),
                        icon:
                            chat.isActiveSending
                                ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    valueColor: AlwaysStoppedAnimation<Color>(
                                      AppColors.primaryColor,
                                    ),
                                  ),
                                )
                                : const Icon(
                                  Icons.send,
                                  color: AppColors.primaryColor,
                                ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.connected});

  final bool connected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        CircleAvatar(
          radius: 5,
          backgroundColor:
              connected ? AppColors.greenColor : AppColors.greyLightColor,
        ),
        const SizedBox(width: 6),
        Text(
          connected ? l10n.online : l10n.offline,
          style: Theme.of(context).textTheme.bodySmall!.copyWith(
            color: connected ? AppColors.greenColor : AppColors.greyLightColor,
          ),
        ),
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onPromptSelected});

  final ValueChanged<String> onPromptSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final prompts = <String>[
      l10n.emptyPromptOne,
      l10n.emptyPromptTwo,
      l10n.emptyPromptThree,
    ];
    return SingleChildScrollView(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Image.asset(AppAssets.onboarding, height: 140),
              const SizedBox(height: 12),
              Text(
                l10n.emptyTitle,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
              const SizedBox(height: 6),
              Text(
                l10n.emptySubtitle,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: <Widget>[
                  for (final prompt in prompts)
                    ActionChip(
                      label: Text(prompt),
                      onPressed: () => onPromptSelected(prompt),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MessageBubble extends ConsumerWidget {
  const _MessageBubble({
    required this.message,
    required this.isLast,
    required this.streaming,
  });

  final Message message;

  /// Whether this is the newest turn - only the newest turn may be retried.
  final bool isLast;

  /// The answer is still arriving. Rendered as plain text: re-parsing markdown
  /// on every token exceeds a frame budget and resets the selection.
  final bool streaming;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isUser = message.isUser;

    final Color background;
    final Color foreground;
    if (isUser) {
      background = AppColors.primaryColor;
      foreground = AppColors.whiteColor;
    } else if (message.isError) {
      background = AppColors.errorBubble;
      foreground = isDark ? AppColors.whiteColor : AppColors.greyColor;
    } else {
      background =
          isDark
              ? AppColors.assistantBubbleDark
              : AppColors.assistantBubbleLight;
      foreground =
          isDark
              ? AppColors.onAssistantBubbleDark
              : AppColors.onAssistantBubbleLight;
    }

    return Semantics(
      label:
          isUser
              ? l10n.youSaid
              : (message.isError ? l10n.errorLabel : l10n.aiSaid),
      child: Align(
        // Directional so the outgoing bubble sits on the trailing edge in both
        // LTR and RTL, and the tail mirrors with the text direction.
        alignment:
            isUser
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
              bottomStart: Radius.circular(isUser ? 20 : 0),
              bottomEnd: Radius.circular(isUser ? 0 : 20),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (!isUser && (message.reasoning ?? '').trim().isNotEmpty) ...[
                Text(
                  l10n.thinking,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: foreground.withValues(alpha: 0.7),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  message.reasoning!.trim(),
                  style: TextStyle(
                    fontSize: 12,
                    fontStyle: FontStyle.italic,
                    color: foreground.withValues(alpha: 0.75),
                  ),
                ),
                const SizedBox(height: 6),
              ],
              if (isUser || message.isError || streaming)
                Text(
                  // App-generated failures are tagged with a code because the
                  // chat layer has no BuildContext; provider text is passed
                  // through as-is.
                  switch (message.errorCode) {
                    ChatErrorCode.reasoningBudget => l10n.errorReasoningBudget,
                    ChatErrorCode.notConfigured => l10n.errorNotConfigured,
                    ChatErrorCode.network => l10n.errorNetwork,
                    ChatErrorCode.unauthorized => l10n.errorUnauthorized,
                    ChatErrorCode.rateLimited => l10n.errorRateLimited,
                    ChatErrorCode.invalidRequest => l10n.errorInvalidRequest,
                    ChatErrorCode.server => l10n.errorServer,
                    ChatErrorCode.unknown => l10n.errorUnknown,
                    null => message.text,
                  },
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: isUser ? FontWeight.w600 : FontWeight.w400,
                    color: foreground,
                  ),
                )
              else
                MarkdownBody(
                  data: message.text,
                  selectable: true,
                  // Fenced blocks are forced LTR: an RTL layout would
                  // otherwise reorder operators and punctuation.
                  builders: <String, MarkdownElementBuilder>{
                    'pre': LtrCodeBlockBuilder(foreground: foreground),
                  },
                  // None of the provider's content is trusted enough to fetch
                  // an arbitrary URL or read a local file from a markdown image.
                  imageBuilder:
                      (uri, title, alt) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text(
                          '[]',
                          style: TextStyle(
                            fontSize: 12,
                            fontStyle: FontStyle.italic,
                            color: foreground.withValues(alpha: 0.7),
                          ),
                        ),
                      ),
                  styleSheet: MarkdownStyleSheet.fromTheme(
                    Theme.of(context),
                  ).copyWith(
                    p: TextStyle(fontSize: 14, color: foreground),
                    code: TextStyle(
                      fontSize: 13,
                      backgroundColor: foreground.withValues(alpha: 0.12),
                      color: foreground,
                    ),
                    codeblockDecoration: BoxDecoration(
                      color: foreground.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    blockquoteDecoration: BoxDecoration(
                      border: Border(
                        left: BorderSide(
                          color: foreground.withValues(alpha: 0.4),
                          width: 3,
                        ),
                      ),
                    ),
                  ),
                ),
              if (!isUser && !message.isError && message.truncated)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    l10n.answerTruncated,
                    style: TextStyle(
                      fontSize: 11,
                      fontStyle: FontStyle.italic,
                      color: foreground.withValues(alpha: 0.7),
                    ),
                  ),
                ),
              if (!isUser && message.text.trim().isNotEmpty)
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: IconButton(
                    tooltip: l10n.copyMessage,
                    // 48x48 minimum tap target (house rule).
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    onPressed: () async {
                      await Clipboard.setData(
                        ClipboardData(text: message.text),
                      );
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(l10n.copiedToClipboard)),
                      );
                    },
                    icon: Icon(
                      Icons.copy_rounded,
                      size: 16,
                      color: foreground.withValues(alpha: 0.6),
                    ),
                  ),
                ),
              if (message.isError && isLast)
                TextButton.icon(
                  // Retry must not look enabled while another request holds
                  // the single in-flight slot.
                  onPressed:
                      ref.watch(chatProvider).isSending
                          ? null
                          : () => ref.read(chatProvider.notifier).retry(),
                  icon: const Icon(Icons.refresh, size: 16),
                  label: Text(l10n.retry),
                  style: TextButton.styleFrom(foregroundColor: foreground),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
